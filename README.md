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



---

## UK557-WST2I2C-PRO (firmware v2.8.5) — throughput update and documentation

Firmware v2.8.5 keeps the v2.8.2 CLI protocol byte-compatible (commands, replies, ANSI/CRLF, Hex output, `wb` payload, `ewb` semantics) and only changes the internal data path: single-character echo on line-end input, 1 ms main-loop tick, SCL-adaptive I²C read framing (100 kHz ≤27 B / 400 kHz ≤111 B / 1 MHz ≤128 B), and no idle delay in binary receive.

Measured on FRAM MB85RC256V @0x50 (32 KiB) with generic commands (`wb` frame writes + `[addr hi lo r:n]` transaction reads) and a 1 ms host timer:

- 32 KiB @400 kHz: write 10.2 -> 15.4 kB/s (+51%), read 8.0 -> 12.2 kB/s (+52%)
- 8 KiB @1 MHz: write 12.3 -> 17.9 kB/s (+45%), read 15.1 kB/s (v2.8.2 1 MHz reads were misaligned byte-streams; fixed)
- `ping`: 8.6 -> 4.5 ms; text Hex write: 471 -> 1,636 B/s

All UK557 web pages now default to a **100 kHz** I²C clock (auto-applied after connect) to match the onboard 10 kΩ pull-ups; 400 kHz / 1 MHz need the pull-ups replaced (2.2-4.7 kΩ / ~1 kΩ).

- Console: https://pythoniot.github.io/WebSerial/uk557.html
- Quick Start: https://pythoniot.github.io/WebSerial/uk557-1m.html
- Application Note: https://pythoniot.github.io/WebSerial/uk557-an.html
- Datasheet: https://pythoniot.github.io/WebSerial/uk557-ds.html
