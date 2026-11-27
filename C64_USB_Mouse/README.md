# C64 USB Mouse - USB Mouse to C64 Control Port Adapter
With this small adapter, a standard USB mouse can be connected to the control port of a Commodore 64 or 128. The C64 treats it like a Commodore 1351 proportional mouse, so it works with GEOS and all other software that supports the 1351. A CH554E microcontroller acts as the USB host for the mouse and emulates the 1351 signals on the paddle inputs of the SID.

![C64_USB_Mouse_pic1.jpg](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_pic1.jpg)

# Hardware
## Schematic
![C64_USB_Mouse_wiring.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_wiring.png)

The adapter is powered by the C64 via pin 7 of the control port (+5V). The same 5V supply the USB mouse via the USB-A socket. The two paddle lines POTX and POTY are connected to the microcontroller via 1k resistors, which limit the current in case the microcontroller and the SID drive a line at the same time. The mouse buttons are switched to the joystick lines FIRE (left button) and UP (right button). The BOOT button pulls D+ to 3.3V and is only needed for firmware updates.

## CH554E 8-bit USB Host Microcontroller
The CH554E is a low-cost, enhanced E8051 core microcontroller in a tiny MSOP-10 package. In contrast to the CH552, it has an integrated USB 2.0 controller that also supports the USB host mode, so a USB device can be connected directly. The CH554E runs at 24 MHz from its internal oscillator, no crystal is needed. It has a factory built-in bootloader, so firmware can be uploaded directly via USB without the need for an additional programming device.

## Commodore 64 9-pin Control Port
|Pin|Signal|Connected to|
|:-:|:-|:-|
|1|Joy 0 (UP)|right mouse button (P1.7)|
|2|Joy 1 (DOWN)|-|
|3|Joy 2 (LEFT)|-|
|4|Joy 3 (RIGHT)|-|
|5|POT Y|POTY (P1.5) via 1k|
|6|FIRE|left mouse button (P1.6)|
|7|+5V|supply of the adapter and the mouse|
|8|GND|GND|
|9|POT X|POTX (P1.4) via 1k|

![C64_USB_Mouse_pic2.jpg](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_pic2.jpg)
![C64_USB_Mouse_pic6.jpg](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_pic6.jpg)

# Firmware
## Features
- USB host for standard USB mice (HID boot protocol), wired mice as well as wireless mice with USB receiver, low-speed and full-speed. The mouse can be plugged in and changed while the C64 is running.
- Emulates a Commodore 1351 proportional mouse: the position (MOD 64) is transmitted to the SID registers POTX and POTY in every measuring cycle of the SID, the left button acts as FIRE, the right button as joystick UP.
- Works on PAL and NTSC machines without any settings: the clock of the SID is measured continuously.
- Cycle-exact timing: the start of each SID cycle is detected within a few clock cycles, and the lines are charged by a cycle-exact assembler routine, so the values read by the C64 stay stable while the mouse does not move.
- Between the charge pulses, the lines are held by the weak pull-up only, so the SID always pulls them to 0 V at the real start of its cycle. Every start is checked, dips caused by the analog multiplexer are ignored. The lines are charged in every cycle, so the C64 never reads 255 (no jumps of the pointer).
- Adjustable speed (divider for the counts of the USB mouse) and a speed limit, so the position never changes by more than the 1351 driver can follow between two reads (no jumps of the pointer, even with fast movements of high-resolution mice).
- Works in control port 1 or 2; keeps the timing while the keyboard scan of the C64 temporarily switches the analog multiplexer to the other port.

## Structure
The firmware is written in C for the SDCC compiler. The structure follows the [MCU Templates](https://github.com/wagiminator/MCU-Templates), the USB host part is the *host_mouse* library of the templates:

|File|Content|
|:-|:-|
|config.h|central configuration: pins, USB host buffer, 1351 emulation, mouse speed|
|makefile|build and upload with SDCC and chprog|
|usb_mouse.ino|wrapper for the Arduino IDE (ch55xduino)|
|src/main.c|application: reads the USB mouse, converts the movement, sets the buttons|
|src/pot1351.c/h|Commodore 1351 POT emulation (TIMER2 time base, TIMER0, cycle-exact charge pulses)|
|src/host_mouse.c/h|USB host class driver for a mouse (boot protocol)|
|src/usb_host.c/h, src/usb.h|USB host for the CH554: enumeration, control and interrupt transfers|
|src/tim2.h|TIMER2 functions (used as free-running time base)|
|src/system.h, src/gpio.h, src/delay.c/h|clock, GPIO and delay functions|
|src/ch554.h|register definitions|
|src/config.h|forwards to config.h in the project folder (needed for the Arduino IDE)|

The test program for the C64 is in [software/mousetest](https://github.com/wagiminator/C64-Collection/tree/master/C64_USB_Mouse/software/mousetest) (see below).

## How the Firmware Works
**The 1351 principle.** The SID has two analog inputs per control port that were designed for paddles. It measures them every 512 cycles of its clock (about 520 µs): for 256 cycles it discharges the capacitors on the POT lines, then it counts the cycles until the voltage, driven by the potentiometer of the paddle, reaches a threshold. The 1351 mouse does not use a potentiometer. Instead, it charges the capacitor quickly at a time of its choice, 256 + 64 to 190 cycles after the start of the measurement. So the C64 reads values from 64 to 190 in POTX and POTY: bits 1 to 6 are the position of the mouse MOD 64, bit 0 is a "noise" bit, bit 7 is not used. The driver on the C64 reads both registers about 50 or 60 times per second and moves the pointer by the difference to the last value. A difference of one count (the noise bit) is ignored.

**Time base.** TIMER2 runs freely with the system clock of 24 MHz. All times (starts of the SID cycles, charge pulses) are TIMER2 counts, i.e. they have a resolution of 1/24 µs. The distance between two starts of a SID cycle is 512 SID cycles (1.92 kHz on PAL, 2.00 kHz on NTSC); it gives the SID clock and is averaged over 16 values for sub-count precision. Thus the adapter works on PAL (985 kHz) and NTSC (1023 kHz) machines alike, and also compensates the tolerance of the internal oscillator of the CH554. The capture function of TIMER2 on P1.4 (CAP1) is not used: on the CH554E it did not capture the edges on POTX in the tests (oscilloscope measurements with a diagnostic firmware), which made firmware versions up to 1.5 fail on the real hardware.

**Charge pulses.** For each SID cycle, the firmware calculates the two times at which POTX and POTY must be charged from the start of the cycle and the current position. TIMER0 is set to fire 16 µs before the first one. Its interrupt waits for the exact TIMER2 count: first with a 16-bit loop, then with a cycle-exact assembler routine that reads the low byte of the timer once more and jumps into a "slide" of NOP instructions, so that the pin is always set the same number of cycles after the target time. The pin is switched from high impedance to push-pull high and charges the capacitor of the C64 via the 1k resistor (time constant about 1 µs, the same for all values, so it only shifts all positions equally). If both lines must be charged at nearly the same time, both are handled in one interrupt, the second one with an exact delay from a second NOP slide. If the second time is far away, TIMER0 fires again. All in all, the interrupt needs about 15% of the CPU time.

**Holding the lines.** 8 µs after the last charge pulse, both lines are switched to the weak internal pull-up (quasi-bidirectional mode, about 70 µA) and stay there until the SID starts the next cycle. The weak pull-up holds them high against the leakage current of the SID pins, which pulls an open line towards about 2 V (in the first firmware version the lines were left open, and the slowly dropping voltage was taken as a start at wrong times). Holding the lines with the push-pull output does not work either: the discharge transistor of the SID is quite weak (about 0.7 kΩ), and against the push-pull output and the 1k resistor it only pulls the line down to about 2 V, which the CH554 does not see as low (oscilloscope measurements of versions 1.2 and 1.3 showed exactly this plateau). Against the weak pull-up, the SID pulls the line to 0 V at once, at the real start of its cycle, no matter whether the firmware expects it or not. After the start, both lines are high impedance until they are charged.

**Finding the start of each cycle.** 24 µs before the next start is expected, TIMER0 polls POTX in a tight assembler loop (one check every 4 clock cycles) until the SID pulls it low, or until 24 µs after the expected start. Not every falling edge is a start: the keyboard scan of the C64 uses the same port lines that switch the analog multiplexer (a 4066) between the two control ports, i.e. the mouse port is disconnected and connected again several times per frame, and each time the charge of the capacitor on the SID side pulls the line down for some ten microseconds. Therefore TIMER0 checks the line again 100 µs later: only at a real start the SID still holds it low (it discharges for 256 cycles). A real start sets the start of the new cycle and updates the period. If the port is deselected and no start comes, the firmware continues with the start predicted from the period and charges the lines anyway, so the SID never reads 255. After 64 cycles without a start, the cycle is searched again.

**Searching the cycle.** After power-up, or when the cycle was lost, the main loop searches the cycle (POT_update, blocking with interrupts disabled for max. 2.3 ms): with the lines held by the weak pull-up, it polls POTX for falling edges after which the line stays low for 100 µs. Three such starts with two equal distances that match a SID clock between 0.9 and 1.1 MHz give the start and the period of the SID cycle.

**Mouse movement.** The USB host is polled in the main loop without interrupts, so it never delays the charge pulses. The movement reported by the mouse is divided by MOUSE_DIVIDER (the remainder is kept) and collected as pending steps. The position changes by at most one step every MOUSE_RATE SID cycles, i.e. by at most about 19 steps per frame on a PAL machine. The driver on the C64 can only recognize movements of up to 31 steps between two reads, faster movements would make the pointer jump back. Pending steps are limited to MOUSE_BUFFER, so the pointer stops as soon as the mouse stops. Moving the mouse up increases POTY, as with the original 1351.

**Buttons.** The two button pins are open-drain outputs that pull FIRE and UP low while the left or right button is pressed. As with the original 1351, the buttons on control port 1 can interfere with the keyboard.

## Development Notes: The Way to a Working 1351 Emulation
The emulation of the 1351 sounds simple: wait for the SID to start its measurement, then charge the capacitor at the right time. On the real hardware, it took six firmware versions until it worked. The problems and the measurements that solved them are described here, because they may be helpful for similar projects.

### What the SID Does
The SID measures POTX and POTY every 512 cycles of its clock φ2. On a PAL machine (985,248 Hz) this is every 519.7 µs (1.924 kHz), on an NTSC machine (1,022,727 Hz) every 500.6 µs (1.998 kHz). For the first 256 cycles, a transistor in the SID discharges the capacitor on the line. Then it releases the line and counts the cycles until the voltage reaches the threshold of its comparator. The result is latched at the end of the cycle and can be read from $D419 (POTX) and $D41A (POTY). With a paddle, a 470k potentiometer charges the 1nF capacitor slowly; the 1351 instead charges it quickly at the time that corresponds to its position.

Oscilloscope measurements at the control port of a real C64 showed some details that are not in the data sheet:
- The discharge transistor of the SID is quite weak (about 0.7 kΩ including the analog multiplexer). Against an output that drives the line high via the 1k resistor, it only pulls the line down to about 2 V.
- After the discharge, an open line does not stay at 0 V, but slowly rises towards about 1.5 to 2 V (leakage of the SID input).
- An original 1351 mouse keeps the line high until the SID starts the next discharge. The SID pulls it to 0 V within a microsecond. After the discharge, the line slowly rises to about 1 V, then the 1351 charges it quickly. The frequency counter of the oscilloscope shows 1.93 kHz (yellow: POTX, blue: POTY):

![C64_USB_Mouse_scope_1351.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_scope_1351.png)

### The Analog Multiplexer
A C64 has only one SID with one POTX and one POTY input for both control ports. An analog multiplexer (a 4066) connects either control port 1 or 2. It is controlled by bits 6 and 7 of port A of CIA1 ($DC00), which are also columns of the keyboard matrix. Every keyboard scan, e.g. by the KERNAL in the standard interrupt, therefore switches the multiplexer several times. Programs that read a mouse (and the test program) select the port again after the keyboard scan and read the SID registers in the next interrupt, when at least one complete measurement has been done. For the adapter, this means:
- While the other port is selected, the SID does not see the adapter, and the adapter does not see the start of the measurement.
- When the port is connected again, the charge of the capacitor on the SID side pulls the line down for some ten microseconds. Such a dip looks like the start of a measurement, but it is not.

### Pitfalls and Firmware Versions
|Version|Approach|Result on the real C64|Cause (as known now)|
|:-:|:-|:-|:-|
|1.0|Hardware capture of the falling edge on POTX (TIMER2 CAP1 on P1.4), lines open after charging|Buttons work, the pointer jumps, no reaction to movements|The capture never triggered on the CH554E (found only with version 1.5). The charge pulses were placed by the prediction of the firmware, without any relation to the SID cycle. At that time, the leakage of the SID was suspected.|
|1.1|Lines held high after charging until the next cycle|The pointer jumps diagonally, the C64 sometimes reads 255|Same. In addition, the SID could not pull the driven line low.|
|1.2|Lines released shortly before the expected start, blocking search of the cycle|Waveform changes all the time, 1.65 to 1.78 kHz instead of 1.92 kHz, a 2 V plateau at the start of the discharge|Same. The search never found two real starts, the firmware ran with a predicted cycle and charged while the SID was already discharging (2 V plateau).|
|1.3|Weak pull-up 20 µs before the expected start|No change (1.4 to 1.75 kHz)|Same.|
|1.4|Weak pull-up during the whole time between charge and start, every edge checked 100 µs later, lock on three starts with equal distances|Stable signal and pointer, but no reaction to movements|Never locked. The lines stayed on the weak pull-up, which charged them right after the discharge, so the C64 read a constant value of about 40.|
|1.5|Capture on T2EX (the open RST pin) disabled|No change|A diagnostic firmware showed that there was no capture at the starts at all.|
|1.6|POTX polled in a tight assembler loop instead of the hardware capture|Works perfectly|-|

The two pictures below (yellow: POTX, blue: POTY) show version 1.3, where the plateau at about 2 V is the firmware charging while the SID discharges, and version 1.4, which never locked: the weak pull-up raises the lines right after the discharge, there is no charge pulse.

![C64_USB_Mouse_scope_v13.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_scope_v13.png)
![C64_USB_Mouse_scope_v14.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_scope_v14.png)

And this is version 1.6 on the same C64. The waveform looks like the one of the original 1351: the SID pulls the line to 0 V at the start of its cycle, after the discharge the line slowly rises to about 1 V, then the adapter charges it at the time of the current position:

![C64_USB_Mouse_scope_v16.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_scope_v16.png)

### Finding the Real Cause
The firmware was developed with a simulator: an 8051 instruction simulator with the timing of the CH55x, its port modes, TIMER0, TIMER2 and the USB host, an RC model of the POT lines (discharge transistor, leakage, input threshold, noise), the SID measuring cycle, the analog multiplexer and the 1351 driver of the C64. All versions worked in the simulator, because it implemented the TIMER2 capture as described in the data sheet. Each new oscilloscope picture of the real hardware led to a better model of the analog behavior, but not to the cause.

The breakthrough came with a diagnostic firmware (not part of this repository, it only differs in a few lines) that showed its internal state on the free joystick lines: a short pulse on UP for every capture interrupt, longer pulses for the results of the check, and the lock state on FIRE. With POTX on the first channel and UP on the second channel of the oscilloscope (picture below), it was obvious at once: there was no capture at the starts of the SID cycle, only very rarely a pulse at a random time.

![C64_USB_Mouse_scope_diag.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_scope_diag.png)

Why the capture of TIMER2 on P1.4 (CAP1_, alternate pin) does not work on the CH554E is not known; register settings and interrupt vectors were checked. The current firmware does not depend on it: TIMER2 only runs as a time base, and POTX is polled in software. Polling costs a bit more CPU time (about 15% for all interrupts) and the time of the edge is known within a few clock cycles instead of exactly, but this is far below one SID cycle.

### Lessons Learned
- Check the peripherals you depend on directly on the real hardware with a minimal test, before you build complex logic on top of them. A simulator can only be as good as the documentation it is based on.
- A few spare output pins and an oscilloscope make the internal state of a firmware visible. Pulses of different lengths at the time of the event tell more than any counter.
- Do not drive a line that another device must pull low. Hold it with a weak pull-up, so the other side always wins.
- On the C64, always expect the analog multiplexer to switch while you are not looking.

## Configuration
All settings are collected in [config.h](https://github.com/wagiminator/C64-Collection/blob/master/C64_USB_Mouse/software/usb_mouse/config.h) next to the makefile:

|Setting|Default|Description|
|:-|:-|:-|
|PIN_POTX|P14|POTX line, must be P14 (polled by an assembler loop)|
|PIN_POTY|P15|POTY line, another pin of port 1|
|PIN_LEFT, PIN_RIGHT|P16, P17|mouse buttons to FIRE and UP (open-drain)|
|USBH_BUF_SIZE|128|buffer for the configuration descriptor of the mouse|
|MOUSE_DIVIDER|2|USB mouse counts per 1351 step (higher value = slower pointer)|
|MOUSE_RATE|2|min. number of SID cycles (512 µs) per step, speed limit (do not set lower than 2)|
|MOUSE_BUFFER|32|max. number of pending steps per axis|

## Installing the Firmware
The precompiled firmware is [software/usb_mouse/bin/usb_mouse.bin](https://github.com/wagiminator/C64-Collection/raw/master/C64_USB_Mouse/software/usb_mouse/bin/usb_mouse.bin) (and usb_mouse.hex for WCHISPTool). The CH554 has no fuses; the system clock of 24 MHz is set by the firmware.

The firmware is uploaded via the factory built-in USB bootloader of the CH554. Since the adapter has a USB-A socket, you need a USB-A male to USB-A male cable. Never connect the adapter to the C64 and the PC at the same time!

### Preparing the CH55x Bootloader
On Linux you do not need to install a driver, but you need to grant access permissions:
```
echo 'SUBSYSTEM=="usb", ATTR{idVendor}=="4348", ATTR{idProduct}=="55e0", MODE="666"' | sudo tee /etc/udev/rules.d/99-ch55x.rules
echo 'SUBSYSTEM=="usb", ATTR{idVendor}=="1a86", ATTR{idProduct}=="55e0", MODE="666"' | sudo tee -a /etc/udev/rules.d/99-ch55x.rules
sudo udevadm control --reload-rules
```

On Windows, you need the [CH372 driver](http://www.wch-ic.com/downloads/CH372DRV_EXE.html) for WCHISPTool. Alternatively, use the [Zadig](https://zadig.akeo.ie/) tool: click "Options" -> "List All Devices", select the USB module and install the libusb-win32 driver (for chprog) or the WinUSB driver (for the web app). The adapter must be in bootloader mode for this.

### Entering Bootloader Mode
A brand-new chip starts automatically in bootloader mode as soon as it is connected to the PC via USB. Once firmware has been uploaded, the bootloader must be started manually: disconnect the adapter from the C64 and the PC, press and hold the BOOT button while connecting the adapter to the USB port of your PC. The chip now starts in bootloader mode, the BOOT button can be released and new firmware can be uploaded within the next couple of seconds.

### Uploading in the Web Browser
Open the [WCH USB Programmer Web App](https://wagiminator.github.io/apps/chprog/) in Chrome, Edge or Opera on a desktop computer, put the adapter into bootloader mode, connect, choose usb_mouse.bin and click "Flash". Nothing needs to be installed (on Windows, the WinUSB driver is required).

### Uploading with the Python Tool chprog
[chprog.py](https://github.com/wagiminator/MCU-Flash-Tools/blob/main/chprog.py) from the [MCU-Flash-Tools](https://github.com/wagiminator/MCU-Flash-Tools) is a small single-file tool that only needs PyUSB (`pip install pyusb`). Alternatively, install the [chprog package](https://pypi.org/project/chprog/) with `pip install chprog`. Put the adapter into bootloader mode and run:
```
python3 chprog.py usb_mouse.bin
```
or
```
chprog usb_mouse.bin
```

### Uploading with WCHISPTool
WCH offers the free but closed-source software [WCHISPTool](https://www.wch.cn/downloads/WCHISPTool_Setup_exe.html) for Windows. Select the CH554, open usb_mouse.hex and upload it.

### Compiling and Uploading with the Makefile
- Install the toolchain: `sudo apt install build-essential sdcc python3 python3-pip` and `pip install chprog`
- Adjust config.h if necessary.
- Open a terminal in the folder software/usb_mouse.
- Put the adapter into bootloader mode and run `make flash` immediately afterwards.

### Compiling and Uploading with the Arduino IDE
This way has not been tested with this firmware yet.
- Install [ch55xduino](https://github.com/DeqingSun/ch55xduino) (see the version in usb_mouse.ino).
- Open software/usb_mouse/usb_mouse.ino.
- Select "CH55x Boards -> CH552 Board", clock source "24 MHz (internal)", upload method "USB" and USB settings "USER CODE /w 266B USB RAM".
- Put the adapter into bootloader mode and click "Upload".

PlatformIO does not support the CH55x, so there is no platformio.ini.

# Operating Instructions
- Plug the adapter into control port 1 or 2 of the switched-off C64. Most software (e.g. GEOS) expects the mouse in port 1.
- Connect a USB mouse to the adapter. The power for the mouse comes from the control port, so prefer simple mice without lighting effects.
- Switch on the C64 and start software that supports the 1351 mouse.
- The mouse can be plugged in or changed at any time, it is recognized within a second.
- If the pointer moves too fast or too slow, change MOUSE_DIVIDER in config.h (many 1351 programs also have their own speed settings).

![C64_USB_Mouse_pic4.jpg](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_pic4.jpg)

## Test Program for the C64
The test program shows the raw values of POTX and POTY, the decoded positions, the buttons and a mouse pointer, which is moved by the same algorithm as the driver in the 1351 manual. The noise counters show how often only the noise bit changed. "$FF READS" counts the reads in which POTX or POTY was 255, i.e. without a 1351 signal; such a read makes the pointer jump and should not occur. With the left mouse button you can draw in the lower half of the screen, with the right button you can erase. Press 1 or 2 to select the control port and SPACE to clear the drawing area. "SIGNAL: NO MOUSE" means that the SID reads 255 on both lines, i.e. no 1351 signal is present in the selected port.

|File|Content|
|:-|:-|
|[mousetest.prg](https://github.com/wagiminator/C64-Collection/raw/master/C64_USB_Mouse/software/mousetest/mousetest.prg)|program file (e.g. for an SD2IEC: LOAD"MOUSETEST",8 and RUN)|
|[mousetest.d64](https://github.com/wagiminator/C64-Collection/raw/master/C64_USB_Mouse/software/mousetest/mousetest.d64)|disk image with the program|
|mousetest.asm|source code (64tass)|
|makefile|build with 64tass and c1541 (`make all`)|

The screenshot shows the test program in the VICE emulator with its 1351 emulation:

![C64_USB_Mouse_mousetest.png](https://raw.githubusercontent.com/wagiminator/C64-Collection/master/C64_USB_Mouse/documentation/C64_USB_Mouse_mousetest.png)

# References, Links and Notes
1. [Commodore 1351 Mouse User's Manual (in the 1351 Mouse Adapter project)](https://github.com/wagiminator/C64-Collection/blob/master/C64_1351_Mouse_Adapter/documentation/1351_manual.txt)
2. [1351 Mouse to USB Adapter (the other direction)](https://github.com/wagiminator/C64-Collection/tree/master/C64_1351_Mouse_Adapter)
3. [CH554 Datasheet](http://www.wch-ic.com/downloads/CH554DS1_PDF.html)
4. [MCU Templates (CH55x template and USB host libraries)](https://github.com/wagiminator/MCU-Templates)
5. [MCU-Flash-Tools: chprog.py](https://github.com/wagiminator/MCU-Flash-Tools)
6. [WCH USB Programmer Web App](https://wagiminator.github.io/apps/chprog/)
7. [CH554E USB Host Development Board](https://github.com/wagiminator/Development-Boards/tree/main/CH554E_HostDevBoard)
8. [SDCC Compiler](https://sdcc.sourceforge.net/)
9. [64tass Assembler](https://tass64.sourceforge.net/)
10. [1351 Mouse at Wikipedia](https://en.wikipedia.org/wiki/Commodore_1351)

# License
![license.png](https://i.creativecommons.org/l/by-sa/3.0/88x31.png)

This work is licensed under Creative Commons Attribution-ShareAlike 3.0 Unported License. 
(http://creativecommons.org/licenses/by-sa/3.0/)
