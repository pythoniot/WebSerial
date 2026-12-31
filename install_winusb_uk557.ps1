<#
.SYNOPSIS
    UK557 (i2c-tiny-usb clone, default VID_0403&PID_C631) WinUSB driver installer.
.DESCRIPTION
    Generates a WinUSB INF for the given VID/PID, removes conflicting third-party
    OEM INF packages for the same VID/PID, clears stale usbflags descriptor cache,
    registers the INF via pnputil, and re-enumerates connected devices so they
    bind to winusb.sys. Equivalent to Zadig -> WinUSB -> Replace Driver.

    NOTE: Only for i2c-tiny-usb protocol UK557 (0403:C631). Do NOT run this on a
    CDC-serial UK557 (16C0:27DD), because WinUSB would replace its serial driver.

    Run as Administrator (the script self-elevates when launched from a file).
    Can also be piped from a URL: irm <url> | iex   (then run elevated manually).
#>
[CmdletBinding()]
param(
    [string]$Vid = '0403',
    [string]$Pid = 'C631'
)

$ErrorActionPreference = 'Stop'

# $PID is a read-only PowerShell automatic variable -> never use it as a variable name.
$DevVid = $Vid.ToUpperInvariant()
$DevPid = $Pid.ToUpperInvariant()
$HardwareId = "USB\VID_${DevVid}&PID_${DevPid}"
$MatchKey = "VID_${DevVid}&PID_${DevPid}"
$InfName = 'uk557_winusb.inf'
$WorkDir = Join-Path $env:TEMP 'uk557_winusb'
$InfPath = Join-Path $WorkDir $InfName

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Inf {
    param([string]$Path)
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    # x64 + x86 unified INF. WinUSB is inbox on Windows 7+; no CatalogFile needed
    # for an unsigned INF (pointing to a non-existent .cat breaks pnputil).
    $content = @"
; UK557 / i2c-tiny-usb WinUSB driver
; $HardwareId
[Version]
Signature="`$Windows NT`$"
Class=USBDevice
ClassGuid={88BAE032-5A81-49f0-BC3D-A4FF138216D6}
Provider=%ProviderName%
DriverVer=01/01/2026,1.0.0.0

[Manufacturer]
%MfgName%=DeviceList,NTamd64,NTx86

[DeviceList.NTamd64]
%DeviceDesc%=WinUSB_Install, $HardwareId

[DeviceList.NTx86]
%DeviceDesc%=WinUSB_Install, $HardwareId

[WinUSB_Install]
Include=winusb.inf
Needs=WINUSB.NT

[WinUSB_Install.Services]
Include=winusb.inf
AddService=WinUSB,0x00000002,WinUSB_SvcInstall

[WinUSB_SvcInstall]
ServiceType=1
StartType=3
ErrorControl=1
ServiceBinary=%12%\winusb.sys

[Strings]
ProviderName="PythonIOT"
MfgName="PythonIOT"
DeviceDesc="UK557 i2c-tiny-usb (WinUSB)"
"@
    Set-Content -Path $Path -Value $content -Encoding ASCII
}

# Self-elevate when launched from a local file; irm|iex has no $PSCommandPath.
if (-not (Test-IsAdmin)) {
    if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
        $extra = @()
        if ($Vid -ne '0403') { $extra += "-Vid $Vid" }
        if ($Pid -ne 'C631') { $extra += "-Pid $Pid" }
        $argLine = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $($extra -join ' ')"
        Write-Host 'Requesting Administrator privileges (UAC -> Yes)...' -ForegroundColor Cyan
        Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -Verb RunAs
        exit 0
    }
    Write-Error 'Please run this script as Administrator (UAC -> Yes).'
}

Write-Host "=== UK557 WinUSB installer : $HardwareId ===" -ForegroundColor Cyan

# 1. Remove conflicting third-party OEM INF packages bound to the same VID/PID.
#    Otherwise Windows may keep picking the old Zadig libusb-win32 INF on re-enumeration.
$infDir = Join-Path $env:WINDIR 'INF'
$oemFiles = Get-ChildItem -Path $infDir -Filter 'oem*.inf' -ErrorAction SilentlyContinue
$conflicts = @()
foreach ($f in $oemFiles) {
    try {
        $text = Get-Content -Path $f.FullName -Raw -ErrorAction Stop
    } catch {
        continue
    }
    if ($text -match [regex]::Escape($MatchKey)) {
        $conflicts += $f.Name
    }
}
foreach ($oem in $conflicts) {
    Write-Host "Removing conflicting OEM INF: $oem" -ForegroundColor Yellow
    & pnputil /delete-driver $oem /uninstall /force 2>$null | Out-Null
}

# 2. Clear stale Windows USB descriptor cache for this VID/PID only.
$flagPrefix = "${DevVid}${DevPid}*"
$flagRoot = 'HKLM:\SYSTEM\CurrentControlSet\Control\usbflags'
Get-ChildItem -Path $flagRoot -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -like $flagPrefix } |
    ForEach-Object {
        Write-Host "Clearing usbflags cache: $($_.PSChildName)" -ForegroundColor Yellow
        Remove-Item -Path $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue
    }

# 3. Write and register the WinUSB INF.
Write-Inf -Path $InfPath
Write-Host "Installing WinUSB INF for $HardwareId ..." -ForegroundColor Cyan
& pnputil /add-driver $InfPath /install
if ($LASTEXITCODE -ne 0) {
    throw "pnputil /add-driver failed with exit code $LASTEXITCODE"
}

# 4. Re-enumerate currently attached devices so they pick up the new INF.
$devs = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceId -like "*$MatchKey*" }
if (-not $devs) {
    Write-Host "INF registered. No $HardwareId device is currently connected." -ForegroundColor Yellow
    Write-Host "Plug in UK557 and Windows will bind WinUSB automatically." -ForegroundColor Yellow
    exit 0
}

foreach ($d in $devs) {
    $svc = (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName 'DEVPKEY_Device_Service' -ErrorAction SilentlyContinue).Data
    if ($svc -eq 'WinUSB') {
        Write-Host "Already WinUSB: $($d.InstanceId)" -ForegroundColor Green
        continue
    }
    Write-Host "Rebinding $($d.InstanceId) (current: $svc) ..." -ForegroundColor Cyan
    & pnputil /remove-device $d.InstanceId 2>$null | Out-Null
}

Start-Sleep -Seconds 1
& pnputil /scan-devices | Out-Null

# 5. Verify.
$after = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceId -like "*$MatchKey*" }
$allOk = $true
foreach ($d in $after) {
    $svc = (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName 'DEVPKEY_Device_Service' -ErrorAction SilentlyContinue).Data
    if ($svc -ne 'WinUSB') { $allOk = $false }
    Write-Host "Result: $($d.InstanceId) -> $svc" -ForegroundColor $(if ($svc -eq 'WinUSB') { 'Green' } else { 'Yellow' })
}

if ($allOk -and $after) {
    Write-Host 'Done. WinUSB is active.' -ForegroundColor Green
} else {
    Write-Host 'Done, but WinUSB is not active on all interfaces.' -ForegroundColor Yellow
    Write-Host 'Try unplug/replug UK557, or use Zadig -> List All Devices -> WinUSB -> Replace Driver.' -ForegroundColor Yellow
}

Write-Host @"

Verify with Python pyusb (optional, for native USB access only):
  pip install pyusb libusb
  python -c "import usb.core; d=usb.core.find(idVendor=0x$DevVid,idProduct=0x$DevPid); print(d)"
WebUSB pages (uk557.html) do NOT need this driver or libusb.
"@ -ForegroundColor Cyan
