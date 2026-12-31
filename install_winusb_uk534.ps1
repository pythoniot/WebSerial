<#
.SYNOPSIS
    UK534-USB4I2C (VID_1C40&PID_0534) one-shot WinUSB driver installer / uninstaller for Windows.

.DESCRIPTION
    Windows does not auto-bind this device to WinUSB (the device does not complete
    the WCID exchange), so this script installs a signed WinUSB driver package
    that hands the device back to the inbox winusb.sys:

      1) locate USB\VID_1C40&PID_0534, remove conflicting oem*.inf packages,
         clear the usbflags\1C400534* descriptor cache
      2) write the embedded signed package (uk534_winusb.inf + .cat + .cer)
      3) trust the publisher certificate in LocalMachine Root + TrustedPublisher
      4) pnputil /add-driver <inf> /install, re-enumerate, verify Service=WinUSB

    Install (elevated PowerShell; the script self-elevates via UAC otherwise):
      powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://pythoniot.github.io/WebSerial/install_winusb_uk534.ps1 | iex"

    Uninstall (removes the package, the device binding, the usbflags cache and
    the signer certificate from LocalMachine My / Root / TrustedPublisher):
      powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://pythoniot.github.io/WebSerial/uninstall_winusb_uk534.ps1 | iex"

    Output files (kept for support):
      %ProgramData%\UK534_WinUSB\install_winusb_uk534.log
      %ProgramData%\UK534_WinUSB\install_record_uk534_winusb_<date>.md
      %ProgramData%\UK534_WinUSB\uninstall_record_uk534_winusb_<date>.md

    Read-only check (nothing changed, no elevation):
      set UK534_CHECK_ONLY=1 before running the same command.
#>

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$RemoteUrl    = 'https://pythoniot.github.io/WebSerial/install_winusb_uk534.ps1'
$UninstallUrl = 'https://pythoniot.github.io/WebSerial/uninstall_winusb_uk534.ps1'
$CheckOnly    = ($env:UK534_CHECK_ONLY -eq '1')
$UninstallMode = ($env:UK534_MODE -eq 'uninstall') -or ($env:UK534_UNINSTALL -eq '1')

$DevVid  = '1C40'
$DevPid  = '0534'
$HwId    = 'USB\VID_1C40&PID_0534'
$Match   = 'VID_1C40&PID_0534'
$FlagPfx = '1C400534*'

$SignerSubject = 'CN=PythonIOT UK534 WinUSB Publisher'
$InfSha256 = '54D952997D825A6DC7A4F9649C3E4B0CEA50DB9699E267095723A6EBFA3F9631'
$CatSha256 = '524A4A2B5A4B8FBE022B231CFB7A62DAAF98FE9605CB0075065354182DB6810'
$CerSha256 = '7AE2B8B886CCCB0A362BD734238333E09AF4042091E5BDD902C72761E27696C2'

# --- Embedded signed WinUSB package (base64, byte-exact; signed 2026-12-31) ---
# uk534_winusb.inf (CatalogFile=uk534_winusb.cat, Include=winusb.inf / Needs=WINUSB.NT)
$PkgInf = 'OyBVSzUzNC1VU0I0STJDIFdpblVTQiBkcml2ZXIgKGdlbmVyYXRlZCBieSBpbnN0YWxsX3dpbnVzYl91azUzNC5wczEpDQo7IEhhcmR3YXJlSUQ6IFVTQlxWSURfMUM0MCZQSURfMDUzNA0KW1ZlcnNpb25dDQpTaWduYXR1cmU9IiRXaW5kb3dzIE5UJCINCkNsYXNzPVVTQkRldmljZQ0KQ2xhc3NHdWlkPXs4OEJBRTAzMi01QTgxLTQ5RjAtQkMzRC1BNEZGMTM4MjE2RDZ9DQpQcm92aWRlcj0lUHJvdmlkZXJOYW1lJQ0KQ2F0YWxvZ0ZpbGU9dWs1MzRfd2ludXNiLmNhdA0KRHJpdmVyVmVyPTEyLzMxLzIwMjYsMjcuMC4wLjANClBucExvY2tkb3duPTENCg0KW01hbnVmYWN0dXJlcl0NCiVNZmdOYW1lJT1EZXZpY2VMaXN0LE5UYW1kNjQsTlR4ODYsTlRhcm02NA0KDQpbRGV2aWNlTGlzdC5OVGFtZDY0XQ0KJURldmljZURlc2MlPVdpblVTQl9JbnN0YWxsLCBVU0JcVklEXzFDNDAmUElEXzA1MzQNCg0KW0RldmljZUxpc3QuTlR4ODZdDQolRGV2aWNlRGVzYyU9V2luVVNCX0luc3RhbGwsIFVTQlxWSURfMUM0MCZQSURfMDUzNA0KDQpbRGV2aWNlTGlzdC5OVGFybTY0XQ0KJURldmljZURlc2MlPVdpblVTQl9JbnN0YWxsLCBVU0JcVklEXzFDNDAmUElEXzA1MzQNCg0KW1dpblVTQl9JbnN0YWxsXQ0KSW5jbHVkZT13aW51c2IuaW5mDQpOZWVkcz1XSU5VU0IuTlQNCg0KW1dpblVTQl9JbnN0YWxsLlNlcnZpY2VzXQ0KSW5jbHVkZT13aW51c2IuaW5mDQpOZWVkcz1XSU5VU0IuTlQuU2VydmljZXMNCg0KW1dpblVTQl9JbnN0YWxsLldkZl0NCkttZGZTZXJ2aWNlPVdJTlVTQiwgV2luVVNCX0luc3RhbGxfV2RmDQoNCltXaW5VU0JfSW5zdGFsbF9XZGZdDQpLbWRmTGlicmFyeVZlcnNpb249MS4xMQ0KDQpbV2luVVNCX0luc3RhbGwuSFddDQpBZGRSZWc9V2luVVNCX0luc3RhbGwuSFcuQWRkUmVnDQoNCltXaW5VU0JfSW5zdGFsbC5IVy5BZGRSZWddDQpIS1IsLERldmljZUludGVyZmFjZUdVSURzLDB4MTAwMDAsIns3QThCNkYyRS01MzQwLTRFMEMtOUYzQi00QzFEMkU1QTAwMDF9Ig0KDQpbU3RyaW5nc10NClByb3ZpZGVyTmFtZT0iUHl0aG9uSU9UIg0KTWZnTmFtZT0iUHl0aG9uSU9UIg0KRGV2aWNlRGVzYz0iVUs1MzQtVVNCNEkyQyAoV2luVVNCKSINCg=='
# uk534_winusb.cat (CatalogFile signed with the publisher cert below)
$PkgCat = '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'
# uk534_winusb_signer.cer (public key of CN=PythonIOT UK534 WinUSB Publisher)
$PkgCer = 'MIIDJjCCAg6gAwIBAgIQUvC6Oz75z6FFLVgridA6KDANBgkqhkiG9w0BAQsFADArMSkwJwYDVQQDDCBQeXRob25JT1QgVUs1MzQgV2luVVNCIFB1Ymxpc2hlcjAeFw0yNjEyMzExMzQ3MTRaFw0zNjEyMzExMzU3MTRaMCsxKTAnBgNVBAMMIFB5dGhvbklPVCBVSzUzNCBXaW5VU0IgUHVibGlzaGVyMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAwVmALgUwLmZ419/4wQwhCQ5QqYvNLJNbgo2hb+2Gi7Sh9tOsQRCEn83vj2qO6VYs6sHMSec0DtNsHT2SGtvGUFXOLuADKcQAHE43CUjLr8EqqtsPtoPajClPjpA0oYRAfTq8VX2kAtensf5JpNx46aZWWCiOqFNbcIwvxTHLQNFr7n+Tpp72KoaoVreXatfwvuVxaeHqh6jO/OdvFUP0KA/FE3+lOKfPgjyJf1MlBhJrWF0UEpROCDnPrR0XJhY/IAce0wmHK5LV20wzRPN04YYcCbq8z9wJeK7UjHon8grhtNjc/vmeWppOqskqudlYSY1fkIYFVJojBOzfGq5Y9QIDAQABo0YwRDAOBgNVHQ8BAf8EBAMCB4AwEwYDVR0lBAwwCgYIKwYBBQUHAwMwHQYDVR0OBBYEFKcIW3YMJCIwjxj7cN9Dg/mkaBL/MA0GCSqGSIb3DQEBCwUAA4IBAQBvYNtgMpRH6UAkOnqKamE2BtkSL3qXK1NujnoloFiDK2TImRro3DwxLrlcOLgdcQd120YelDvJ8TM3/aSdrDPBBpJJ7Wd7UqjlinkfO/Rq599wWjWYGkOsCReFXAGn7rZ1GkwQVIIcC1KTL8lTRsHzeoBSLBDhMXMPrx8atp0aG1MjNXIMBjjmR3Mt4/H97Wk+paYRzhbnvA3K0tR/FX22ynM6RKl8etIZAsqjUVpVThlm0YzHkrPO/1fSFRKB6QUDkxGocxIN3h2cbpamlo2dXa8+5oMcstaIi4qAe+wwaEmC7TBfMfvtMk1t+NjCfb3TRBzaQHtohIdw9kHbZ7aC'

$script:TranscriptOn = $false
$script:Steps  = New-Object System.Collections.Generic.List[object]
$script:PnpOut = ''
$script:Result = 'UNKNOWN'

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-Log {
    param([string]$Msg, [string]$Color = 'Gray')
    Write-Host $Msg -ForegroundColor $Color
}

function Add-Step {
    param([string]$Name, [string]$Action, [string]$Exit, [string]$Outcome)
    $script:Steps.Add([pscustomobject]@{ Name = $Name; Action = $Action; Exit = $Exit; Outcome = $Outcome })
}

function Get-Prop {
    param([string]$InstanceId, [string]$Key)
    return @(Get-PnpDeviceProperty -InstanceId $InstanceId -KeyName $Key -ErrorAction SilentlyContinue).Data
}

function Get-DevRows {
    $out = @()
    $devs = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
              Where-Object { $_.InstanceId -like ('*' + $Match + '*') })
    foreach ($d in $devs) {
        $svc  = @(Get-Prop -InstanceId $d.InstanceId -Key 'DEVPKEY_Device_Service')
        $inf  = @(Get-Prop -InstanceId $d.InstanceId -Key 'DEVPKEY_Device_DriverInfPath')
        $out += [pscustomobject]@{
            InstanceId = $d.InstanceId
            Name       = [string]$d.FriendlyName
            Status     = [string]$d.Status
            Problem    = [string]$d.Problem
            Service    = $(if ($svc.Count -gt 0 -and $svc[0]) { [string]$svc[0] } else { '-' })
            Inf        = $(if ($inf.Count -gt 0 -and $inf[0]) { [string]$inf[0] } else { '-' })
        }
    }
    return $out
}

function Show-Rows {
    param([string]$Title, $Rows)
    Write-Log ('--- ' + $Title + ' ---') 'Magenta'
    if (-not $Rows -or $Rows.Count -eq 0) {
        Write-Log ('  (no ' + $HwId + ' device present)') 'Yellow'
        return
    }
    foreach ($r in $Rows) {
        Write-Log ('  ' + $r.InstanceId)
        Write-Log ('    Name={0} | Status={1} | Problem={2} | Service={3} | Inf={4}' -f $r.Name, $r.Status, $r.Problem, $r.Service, $r.Inf)
    }
}

function Get-UsbFlagsText {
    $sb = New-Object System.Text.StringBuilder
    $root = 'HKLM:\SYSTEM\CurrentControlSet\Control\usbflags'
    $keys = @(Get-ChildItem -Path $root -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like $FlagPfx })
    if ($keys.Count -eq 0) { return '(none)' }
    foreach ($k in $keys) {
        $item = Get-Item $k.PSPath
        $pairs = @()
        if ($item.ValueCount -gt 0) {
            foreach ($n in $item.GetValueNames()) { $pairs += ($n + '=' + ($item.GetValue($n) -join ',')) }
        } else {
            $pairs += '(no values)'
        }
        [void]$sb.AppendLine($k.PSChildName + ' : ' + ($pairs -join ' ; '))
    }
    return $sb.ToString().TrimEnd()
}

function Test-Bound {
    $rows = @(Get-DevRows)
    $bound = @($rows | Where-Object { $_.Service -eq 'WinUSB' -and $_.Status -eq 'OK' })
    return ($bound.Count -gt 0)
}

function Wait-Bound {
    param([int]$Seconds)
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if (Test-Bound) { return $true }
        Start-Sleep -Milliseconds 800
    }
    return (Test-Bound)
}

# ======================= 0. Elevation =======================
$isAdmin = Test-Admin

if (-not $isAdmin -and -not $CheckOnly) {
    Write-Log 'Requesting Administrator privileges (UAC -> Yes)...' 'Cyan'
    try {
        $modePrefix = ''
        if ($UninstallMode) { $modePrefix = '$env:UK534_MODE=''uninstall''; ' }
        if ($PSCommandPath -and (Test-Path -LiteralPath $PSCommandPath) -and ((Split-Path -Leaf $PSCommandPath) -like '*winusb_uk534*.ps1')) {
            $elevArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', ('"' + $PSCommandPath + '"'))
            if ($UninstallMode) {
                $elevArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-Command', ($modePrefix + '& "' + $PSCommandPath + '"'))
            }
        } else {
            $elevArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-Command', ($modePrefix + "irm '" + $RemoteUrl + "' | iex"))
        }
        Start-Process -FilePath 'powershell.exe' -ArgumentList $elevArgs -Verb RunAs -ErrorAction Stop | Out-Null
        Write-Log 'A new elevated PowerShell window is running the script. Follow the RESULT line there.' 'Cyan'
    } catch {
        Write-Log ('ELEVATE_FAILED: ' + $_.Exception.Message) 'Red'
        Write-Log 'Open PowerShell as Administrator and run the same command again.' 'Yellow'
    }
    exit 0
}

# ======================= 1. Work directory + transcript =======================
$WorkDir = $null
if (-not $CheckOnly) {
    try {
        $base = if ($env:ProgramData) { $env:ProgramData } else { $env:TEMP }
        $WorkDir = Join-Path $base 'UK534_WinUSB'
        New-Item -ItemType Directory -Force -Path $WorkDir -ErrorAction Stop | Out-Null
    } catch {
        $WorkDir = Join-Path $env:TEMP 'UK534_WinUSB'
        New-Item -ItemType Directory -Force -Path $WorkDir -ErrorAction SilentlyContinue | Out-Null
    }
    try {
        Start-Transcript -Path (Join-Path $WorkDir 'install_winusb_uk534.log') -Append -Force | Out-Null
        $script:TranscriptOn = $true
    } catch {
        Write-Host ('[WARN] transcript not started: ' + $_.Exception.Message) -ForegroundColor Yellow
    }
}

Write-Log '================================================================' 'Cyan'
if ($UninstallMode) {
    Write-Log ' UK534 WinUSB uninstaller (one-shot)' 'Cyan'
} else {
    Write-Log ' UK534 WinUSB installer (one-shot, signed driver package)' 'Cyan'
}
Write-Log '================================================================' 'Cyan'
Write-Log ('time={0}  host={1}  user={2}  admin={3}  target={4}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $env:USERNAME, $isAdmin, $HwId)

# ======================= 2. Locate device =======================
$rows = @(Get-DevRows)
Show-Rows -Title 'initial state' -Rows $rows
if ($rows.Count -eq 0 -and -not $UninstallMode) {
    Write-Log 'UK534 not present. Plug it in now (waiting up to 20 s)...' 'Yellow'
    $deadline = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 700
        $rows = @(Get-DevRows)
        if ($rows.Count -gt 0) { break }
    }
    $rows = @(Get-DevRows)
    Show-Rows -Title 'state after wait' -Rows $rows
}
if ($rows.Count -eq 0 -and -not $UninstallMode) {
    $script:Result = 'NO_DEVICE: no ' + $HwId + ' present after waiting 20 s.'
    Write-Log ('RESULT: ' + $script:Result) 'Yellow'
    if ($script:TranscriptOn) { try { Stop-Transcript | Out-Null } catch {} }
    exit 2
}

$UsbFlagsBefore = Get-UsbFlagsText

# ======================= 3. Read-only check =======================
if ($CheckOnly) {
    Write-Log ''
    Write-Log 'usbflags:' 'Magenta'
    Write-Log $UsbFlagsBefore
    Write-Log ''
    Write-Log 'RESULT: CHECK-ONLY - state listed above (nothing changed).' 'Yellow'
    exit 0
}

# ======================= 3b. Uninstall =======================
if ($UninstallMode) {
    Write-Log ''
    Write-Log 'Mode: UNINSTALL (driver package, device binding, usbflags cache, signer cert)' 'Cyan'

    # 3b.1 remove driver packages registered for this hardware id
    $pkgs = @()
    $oemFiles = Get-ChildItem -Path (Join-Path $env:WINDIR 'INF') -Filter 'oem*.inf' -ErrorAction SilentlyContinue
    foreach ($f in $oemFiles) {
        try { $t = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop } catch { continue }
        if ($t -match [regex]::Escape($Match)) { $pkgs += $f.Name }
    }
    if ($pkgs.Count -eq 0) {
        Write-Log '  driver package: none registered'
        Add-Step 'delete-driver' ('scan ' + $env:WINDIR + '\INF for ' + $Match) '0' 'none found'
    } else {
        foreach ($oem in $pkgs) {
            Write-Log ('  pnputil /delete-driver ' + $oem + ' /uninstall /force') 'Yellow'
            $o = & pnputil /delete-driver $oem /uninstall /force 2>&1 | Out-String
            Add-Step ('delete-driver ' + $oem) ('pnputil /delete-driver ' + $oem + ' /uninstall /force') ([string]$LASTEXITCODE) (($o -replace '\s+', ' ').Trim())
        }
    }

    # 3b.2 remove device nodes (present or not)
    foreach ($r in @(Get-DevRows)) {
        Write-Log ('  pnputil /remove-device ' + $r.InstanceId) 'Yellow'
        $o = & pnputil /remove-device $r.InstanceId 2>&1 | Out-String
        Add-Step 'remove-device' ('pnputil /remove-device ' + $r.InstanceId) ([string]$LASTEXITCODE) (($o -replace '\s+', ' ').Trim())
    }

    # 3b.3 clear usbflags descriptor cache
    $cleared = 0
    $flagRoot = 'HKLM:\SYSTEM\CurrentControlSet\Control\usbflags'
    Get-ChildItem -Path $flagRoot -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -like $FlagPfx } |
        ForEach-Object {
            Write-Log ('  removing usbflags\' + $_.PSChildName) 'Yellow'
            Remove-Item -Path $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue
            $cleared++
        }
    Write-Log ('  usbflags cleared: ' + $cleared)
    Add-Step 'clear-usbflags' ('delete ' + $flagRoot + '\' + $FlagPfx) '0' ('removed ' + $cleared)

    # 3b.4 drop the signer certificate from the machine stores
    $removedCerts = 0
    foreach ($store in @('My', 'Root', 'TrustedPublisher')) {
        $storePath = 'Cert:\LocalMachine\' + $store
        $certs = @(Get-ChildItem -Path $storePath -ErrorAction SilentlyContinue |
                   Where-Object { $_.Subject -eq $SignerSubject })
        foreach ($c in $certs) {
            try {
                Remove-Item -Path $c.PSPath -Force -ErrorAction Stop
                $removedCerts++
                Write-Log ('  certificate removed from LocalMachine\' + $store + ' (thumb ' + $c.Thumbprint + ')') 'Yellow'
                Add-Step ('remove-cert ' + $store) ($storePath + ' ' + $SignerSubject) '0' ('thumb ' + $c.Thumbprint)
            } catch {
                Add-Step ('remove-cert ' + $store) ($storePath + ' ' + $SignerSubject) '1' $_.Exception.Message
            }
        }
    }
    Write-Log ('  certificates removed: ' + $removedCerts)

    # 3b.5 rescan so the device falls back to the unbound (other device) state
    $o3 = & pnputil /scan-devices 2>&1 | Out-String
    Add-Step 'scan-devices' 'pnputil /scan-devices' ([string]$LASTEXITCODE) (($o3 -replace '\s+', ' ').Trim())

    # 3b.6 verify: no package, no certificate, not bound to WinUSB
    $leftPkg = 0
    foreach ($f in @(Get-ChildItem -Path (Join-Path $env:WINDIR 'INF') -Filter 'oem*.inf' -ErrorAction SilentlyContinue)) {
        try { $t = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop } catch { continue }
        if ($t -match [regex]::Escape($Match)) { $leftPkg++ }
    }
    $leftCert = 0
    foreach ($store in @('My', 'Root', 'TrustedPublisher')) {
        $leftCert += @(Get-ChildItem -Path ('Cert:\LocalMachine\' + $store) -ErrorAction SilentlyContinue |
                       Where-Object { $_.Subject -eq $SignerSubject }).Count
    }
    $boundAfter = Test-Bound
    if ($leftPkg -eq 0 -and $leftCert -eq 0 -and -not $boundAfter) {
        $script:Result = 'OK - uninstalled (no package, no certificate, device unbound)'
        Write-Log $script:Result 'Green'
    } else {
        $script:Result = 'UNINSTALL_INCOMPLETE (packages=' + $leftPkg + ' certs=' + $leftCert + ' bound=' + $boundAfter + ')'
        Write-Log $script:Result 'Yellow'
    }
}

# ======================= 4. Install =======================
if (Test-Bound) {
    Write-Log 'Already bound to WinUSB - nothing to change.' 'Green'
    $script:Result = 'OK - already WinUSB (nothing to change)'
}

# 4.1 Remove conflicting OEM INF packages for the same VID/PID
if ($script:Result -eq 'UNKNOWN') {
    $conflicts = @()
    $oemFiles = Get-ChildItem -Path (Join-Path $env:WINDIR 'INF') -Filter 'oem*.inf' -ErrorAction SilentlyContinue
    foreach ($f in $oemFiles) {
        try { $t = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop } catch { continue }
        if ($t -match [regex]::Escape($Match)) { $conflicts += $f.Name }
    }
    if ($conflicts.Count -eq 0) {
        Write-Log 'Conflicting OEM INF: none'
        Add-Step 'remove-conflict' ('scan ' + $env:WINDIR + '\INF for ' + $Match) '0' 'none found'
    } else {
        foreach ($oem in $conflicts) {
            Write-Log ('Removing conflicting OEM INF: ' + $oem) 'Yellow'
            $o = & pnputil /delete-driver $oem /uninstall /force 2>&1 | Out-String
            $rc = $LASTEXITCODE
            Add-Step ('remove-conflict ' + $oem) ('pnputil /delete-driver ' + $oem + ' /uninstall /force') ([string]$rc) (($o -replace '\s+', ' ').Trim())
        }
    }
}

# 4.2 Clear stale usbflags descriptor cache
if ($script:Result -eq 'UNKNOWN') {
    $cleared = 0
    $flagRoot = 'HKLM:\SYSTEM\CurrentControlSet\Control\usbflags'
    Get-ChildItem -Path $flagRoot -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -like $FlagPfx } |
        ForEach-Object {
            Write-Log ('  removing usbflags\' + $_.PSChildName) 'Yellow'
            Remove-Item -Path $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue
            $cleared++
        }
    Write-Log ('usbflags cleared: ' + $cleared)
    Add-Step 'clear-usbflags' ('delete ' + $flagRoot + '\' + $FlagPfx + ' (' + $cleared + ' key)') '0' ('removed ' + $cleared)
}

# 4.3 Write the embedded signed package and verify its hashes
$DriverDir = Join-Path $WorkDir 'driver'
$InfPath = Join-Path $DriverDir 'uk534_winusb.inf'
$CatPath = Join-Path $DriverDir 'uk534_winusb.cat'
$CerPath = Join-Path $DriverDir 'uk534_winusb_signer.cer'
$CertThumb = '-'
if ($script:Result -eq 'UNKNOWN') {
    try {
        New-Item -ItemType Directory -Force -Path $DriverDir -ErrorAction Stop | Out-Null
        [IO.File]::WriteAllBytes($InfPath, [Convert]::FromBase64String($PkgInf))
        [IO.File]::WriteAllBytes($CatPath, [Convert]::FromBase64String($PkgCat))
        [IO.File]::WriteAllBytes($CerPath, [Convert]::FromBase64String($PkgCer))
        $h1 = (Get-FileHash -LiteralPath $InfPath -Algorithm SHA256).Hash
        $h2 = (Get-FileHash -LiteralPath $CatPath -Algorithm SHA256).Hash
        $h3 = (Get-FileHash -LiteralPath $CerPath -Algorithm SHA256).Hash
        Write-Log ('  package written: ' + $DriverDir)
        Add-Step 'write-package' $DriverDir '0' ('inf=' + $h1.Substring(0, 12) + ' cat=' + $h2.Substring(0, 12) + ' cer=' + $h3.Substring(0, 12))
        if ($h1 -ne $InfSha256 -or $h2 -ne $CatSha256 -or $h3 -ne $CerSha256) {
            $script:Result = 'PACKAGE_CORRUPT: embedded package hash mismatch.'
            Write-Log $script:Result 'Red'
        }
    } catch {
        $script:Result = 'PACKAGE_WRITE_FAILED: ' + $_.Exception.Message
        Write-Log $script:Result 'Red'
    }
}

# 4.4 Trust the publisher certificate (LocalMachine Root + TrustedPublisher)
if ($script:Result -eq 'UNKNOWN') {
    try {
        $cerObj = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($CerPath)
        $CertThumb = $cerObj.Thumbprint
        $needRoot = -not (Test-Path -Path ('Cert:\LocalMachine\Root\' + $CertThumb))
        $needPub  = -not (Test-Path -Path ('Cert:\LocalMachine\TrustedPublisher\' + $CertThumb))
        if ($needRoot) { Import-Certificate -FilePath $CerPath -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null }
        if ($needPub)  { Import-Certificate -FilePath $CerPath -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null }
        Write-Log ('  signer cert: ' + $cerObj.Subject + ' | thumb=' + $CertThumb)
        Write-Log ('  trusted: Root(added={0}) TrustedPublisher(added={1})' -f $needRoot, $needPub)
        Add-Step 'trust-signer' ('LocalMachine Root + TrustedPublisher: ' + $SignerSubject) '0' ('thumb=' + $CertThumb + '; rootAdded=' + $needRoot + '; pubAdded=' + $needPub)
    } catch {
        $script:Result = 'CERT_FAILED: ' + $_.Exception.Message
        Write-Log $script:Result 'Red'
    }
}

# 4.5 Register + install the signed package, re-enumerate, verify
if ($script:Result -eq 'UNKNOWN') {
    Write-Log ('  pnputil /add-driver "' + $InfPath + '" /install') 'Yellow'
    $o = & pnputil /add-driver $InfPath /install 2>&1 | Out-String
    $rc = $LASTEXITCODE
    $script:PnpOut = $o.Trim()
    Write-Log $script:PnpOut
    Write-Log ('  exit=' + $rc)
    Add-Step 'add-driver' ('pnputil /add-driver ' + $InfPath + ' /install') ([string]$rc) (($script:PnpOut -replace '\r?\n', ' | '))
    if ($rc -ne 0) {
        $script:Result = 'INF_ADD_FAILED exit=' + $rc + ' (see pnputil output above)'
        Write-Log $script:Result 'Red'
    } else {
        $ok = Wait-Bound -Seconds 15
        if (-not $ok) {
            foreach ($r in @(Get-DevRows)) {
                if ($r.Service -ne 'WinUSB') {
                    Write-Log ('  pnputil /remove-device ' + $r.InstanceId) 'Yellow'
                    $o2 = & pnputil /remove-device $r.InstanceId 2>&1 | Out-String
                    Add-Step 'remove-device' ('pnputil /remove-device ' + $r.InstanceId) ([string]$LASTEXITCODE) (($o2 -replace '\s+', ' ').Trim())
                }
            }
            Start-Sleep -Seconds 1
            $o3 = & pnputil /scan-devices 2>&1 | Out-String
            Add-Step 'scan-devices' 'pnputil /scan-devices' ([string]$LASTEXITCODE) (($o3 -replace '\s+', ' ').Trim())
            $ok = Wait-Bound -Seconds 20
        }
        if ($ok) {
            $script:Result = 'OK - WinUSB bound (signed package installed, Service=WinUSB)'
            Write-Log $script:Result 'Green'
        } else {
            $script:Result = 'INF_ADDED_BUT_NOT_BOUND: INF registered but Service is not WinUSB; unplug/replug UK534 and run again.'
            Write-Log $script:Result 'Yellow'
        }
    }
}

# ======================= 5. Final state + record =======================
$final = @(Get-DevRows)
Write-Log ''
Show-Rows -Title 'final state' -Rows $final
$UsbFlagsAfter = Get-UsbFlagsText

if ($WorkDir) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# UK534 WinUSB ' + $(if ($UninstallMode) { 'uninstall' } else { 'install' }) + ' record (one-shot online script)')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| Item | Value |')
    [void]$sb.AppendLine('|---|---|')
    [void]$sb.AppendLine(('| Time | {0} |' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')))
    [void]$sb.AppendLine(('| Host / User | {0} / {1} |' -f $env:COMPUTERNAME, $env:USERNAME))
    [void]$sb.AppendLine(('| Target | {0} |' -f $HwId))
    [void]$sb.AppendLine(('| Result | {0} |' -f $script:Result))
    [void]$sb.AppendLine(('| Signer cert | {0} (thumb {1}) |' -f $SignerSubject, $CertThumb))
    [void]$sb.AppendLine(('| Package dir | {0} |' -f $DriverDir))
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## usbflags before')
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine($UsbFlagsBefore)
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine('## usbflags after')
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine($UsbFlagsAfter)
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine('## Steps')
    [void]$sb.AppendLine('| # | Step | Command | exit | Outcome |')
    [void]$sb.AppendLine('|---:|---|---|---:|---|')
    $i = 0
    foreach ($s in $script:Steps) {
        $i++
        $outcome = [string]$s.Outcome
        if ($outcome.Length -gt 160) { $outcome = $outcome.Substring(0, 157) + '...' }
        [void]$sb.AppendLine(('| {0} | {1} | `{2}` | {3} | {4} |' -f $i, $s.Name, ([string]$s.Action), $s.Exit, ($outcome -replace '\|', '/')))
    }
    [void]$sb.AppendLine('')
    if ($script:PnpOut) {
        [void]$sb.AppendLine('## pnputil /add-driver output')
        [void]$sb.AppendLine('```')
        [void]$sb.AppendLine($script:PnpOut)
        [void]$sb.AppendLine('```')
        [void]$sb.AppendLine('')
    }
    [void]$sb.AppendLine('## Final device state')
    [void]$sb.AppendLine('| InstanceId | Name | Status | Problem | Service | Inf |')
    [void]$sb.AppendLine('|---|---|---|---|---|---|')
    foreach ($r in $final) {
        [void]$sb.AppendLine(('| `{0}` | {1} | {2} | {3} | {4} | {5} |' -f $r.InstanceId, $r.Name, $r.Status, $r.Problem, $r.Service, $r.Inf))
    }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## Command')
    [void]$sb.AppendLine('```powershell')
    if ($UninstallMode) {
        [void]$sb.AppendLine('powershell -NoProfile -ExecutionPolicy Bypass -c "irm ' + $UninstallUrl + ' | iex"')
    } else {
        [void]$sb.AppendLine('powershell -NoProfile -ExecutionPolicy Bypass -c "irm ' + $RemoteUrl + ' | iex"')
    }
    [void]$sb.AppendLine('```')
    try {
        $recName = 'install_record_uk534_winusb_{0}.md'
        if ($UninstallMode) { $recName = 'uninstall_record_uk534_winusb_{0}.md' }
        $rec = Join-Path $WorkDir ($recName -f (Get-Date -Format 'yyyy-MM-dd'))
        Set-Content -Path $rec -Value $sb.ToString() -Encoding ASCII
        Write-Log ('Record written: ' + $rec) 'Cyan'
    } catch {
        Write-Log ('[WARN] record not written: ' + $_.Exception.Message) 'Yellow'
    }
}

Write-Log ''
Write-Log ('RESULT: ' + $script:Result) $(if ($script:Result -like 'OK*') { 'Green' } else { 'Yellow' })

if ($script:TranscriptOn) { try { Stop-Transcript | Out-Null } catch {} }

if ($script:Result -like 'OK*') { exit 0 } else { exit 1 }
