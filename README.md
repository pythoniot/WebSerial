# web-serial-terminal
Fully web based serial terminal using Serial Web API - Access your serial / USB-Serial device directly from the browser!Working example: https://pythoniot.github.io/WebSerial/index.htmlhttps://bipes.net.br/aroca/web-serial-terminal/August/2021: Works on Google Chrome and MS-Edge without the need of any special option. Still not available on Firefox.When using on a webserver, due to security restrinctions Web Serial API will only worked if served from an HTTPS server. If deployed to HTTP, the connect button will be disabled.

---

## UK534-USB4I2C: Windows WinUSB driver (install / uninstall in one command)

Windows does not auto-bind UK534-USB4I2C (`1C40:0534`) to WinUSB. Both commands are hosted on GitHub Pages together with the online terminal (no `raw.githubusercontent.com` needed).

Install / repair (run once in PowerShell; the script self-elevates via UAC and prints `RESULT: OK`):

    powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://pythoniot.github.io/WebSerial/install_winusb_uk534.ps1 | iex"

Uninstall (removes the driver package, the device binding, the `usbflags` cache and the publisher certificate):

    powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://pythoniot.github.io/WebSerial/uninstall_winusb_uk534.ps1 | iex"

The install command installs a signed WinUSB driver package: the publisher certificate `PythonIOT UK534 WinUSB Publisher` is added to LocalMachine Root + TrustedPublisher; logs and records go to `%ProgramData%\UK534_WinUSB`. Online terminal and guidance: https://pythoniot.github.io/WebSerial/uk534.html (the page itself is the entry even if the browser does not pop up the WebUSB landing page). Linux uses the in-kernel `i2c-tiny-usb` driver and needs no install.
