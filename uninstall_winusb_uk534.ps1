<#
.SYNOPSIS
    UK534-USB4I2C (VID_1C40&PID_0534) one-line WinUSB uninstaller wrapper for Windows.

.DESCRIPTION
    Thin wrapper: switches install_winusb_uk534.ps1 into uninstall mode and runs it.
    Uninstall removes the signed driver package (oem*.inf for this hardware id),
    the device binding, the usbflags\1C400534* cache and the publisher certificate
    from LocalMachine My / Root / TrustedPublisher, then rescans the bus so the
    device falls back to the unbound "other device" state.

    Usage (elevated PowerShell; the script self-elevates via UAC otherwise):
      powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://pythoniot.github.io/WebSerial/uninstall_winusb_uk534.ps1 | iex"

    Read-only check (nothing changed, no elevation):
      set UK534_CHECK_ONLY=1 before running the same command.
#>

$env:UK534_MODE = 'uninstall'
$src = 'https://pythoniot.github.io/WebSerial/install_winusb_uk534.ps1'

$s = Invoke-RestMethod -Uri $src -UseBasicParsing
if ($s -is [byte[]]) { $s = [Text.Encoding]::UTF8.GetString($s) }
Invoke-Expression $s
