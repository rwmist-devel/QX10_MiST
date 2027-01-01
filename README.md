# Epson QX-10 for MiST, SiDi, SiDi128 and Poseidon

[Versión en español](README_es.md)

The Epson QX-10 of 1983, with 256 KB of RAM, 128 KB of video RAM (µPD7220, 640x400), the
monochrome board, two disk drives and the MultiFont card, for the boards of the MiST
family.

It is the Calypso core by Manuel Teira
([teiram/calypso-ports](https://github.com/teiram/calypso-ports/tree/master/qx10),
version 0.3).

| | Poseidon | SiDi128 | MiST | SiDi |
|---|---|---|---|---|
| FPGA | EP4CGX150 | 10CL120 | EP3C25 | EP4CE22 |
| Video | VGA 6 bits | VGA 8 bits | VGA 6 bits | VGA 6 bits |
| Pixel clock | 25.26 MHz | 25.26 MHz | 25.04 MHz | 25.04 MHz |
| Audio | I2S | I2S | sigma-delta | sigma-delta |
| HDMI | – | yes, with sound | – | – |

The video is 31 kHz, straight to the VGA output.

## HDMI (SiDi128)

The SiDi128 build also drives the HDMI connector (ITE IT6613 transmitter), with the
sound. Picture: the same 640x400 picture at 70 Hz, with its 25.04 MHz dot clock; its timing never stops.

- The ARM of the board configures the transmitter over I2C 1 to 2 s after loading the
  core. The core waits in reset 2.5 s at power-on (not after the OSD reset), so that its
  first screen shows up on the TV.
- The HDMI output has a video pipeline of its own (`rtl/hdmi_sidi128.sv`): it is always
  31 kHz whatever the 15/31 kHz option of the VGA output is, its pixel clock is a fixed
  PLL output, and the video timing of the core keeps running through the resets, so
  the TV does not lose sync when the core is reset or the OSD changes. The FPGA never
  resets the transmitter, which would undo the configuration of the ARM.

## Status

Compiles and meets timing on the four boards. Not tested on the boards yet: reports are
welcome.

## How to run

The characters of the MultiFont card must be provided as `QX10.ROM` in the SD card root
folder (it is in `releases/`). They can also be loaded with *Load ROM*. The file has the six
ROMs of the card, of 16 KB each, in this order: 1A, 2A, 1B, 2B, 3A and 3B. Without it the
computer works, but without the card.

The computer starts from the disk in drive A: choose an image with *Drive A* and it boots.
Without a disk it shows `INSERT DISKETTE`.

Choose the keyboard that the system on the disk expects with *Keyboard*. Most American
disks, among them Valdocs and TPM, use HASCI, and the European ones ASCII. CP/M can tell
which one it has enabled in its first screen.

The characters are those of the European computer. American programs draw boxes with
others, and TPM fills the screen with `>` when it clears it. *Load Font* takes the American
ROM, `qga.2e`, with the extension ROM or BIN.

### Disks

EDSK images, with the extension DSK. Programs can write to them, but they cannot format
them. `tools/imd2edsk.py` and `tools/td02edsk.py` convert ImageDisk and TeleDisk files.

### MultiFont card

The European MultiFonts CP/M uses it. Its command `MFONT` shows the text with the
characters of the card, and `NORM` goes back to the normal ones. MFBASIC can also write
with all its typefaces.

`MATRIX.DSK` (in `releases/`) starts CP/M and has a program for the card, `MATRIX`: the
keys from 1 to 9 change its speed, S the size of the letters, and any other ends it. It
needs the HASCI keyboard.

## Keyboard

Letters, digits and the numeric keypad are in their places. The other keys are:

| Key | ASCII | HASCI |
|---|---|---|
| Esc | ESC | STOP |
| F1 to F10 | F1 to F10 | HELP, COPY DISK, UNDO, STORE, RETRIEVE, PRINT, INDEX, MAIL, MENU, CALC |
| F11 | MF1 | SCHED |
| Scroll Lock | BREAK | DRAW |
| Num Lock | PAUSE | |
| Print Screen | SCRN DUMP | DEC TAB |
| Insert | INS | INSERT |
| Delete | DEL | delete to the right |
| Home | HOME | BOLD |
| End | CLS | ITALIC |
| Page Up | HELP | STYLE |
| Page Down | LF | SIZE |
| Caps Lock | CAPS LOCK | SHIFT LOCK |
| Alt | GRPH SHIFT | GRPH SHIFT |
| ' | : and * | ' and " |
| = | ^ and ~ | = and + |
| ` | @ | ^ |

In the ASCII keyboard the symbols with Shift are those of the original: " is Shift and 2,
and = is Shift and -.

## OSD

| Option | Notes |
|---|---|
| Drive A, Drive B | disk images (`.DSK`) |
| Keyboard | ASCII or HASCI |
| Load ROM | the characters of the MultiFont card; restarts the computer |
| Load Font | changes the characters by those of a ROM file of 4 KB |
| MultiFont Card | on or off; use *Reset* after changing it |
| Screen | colour of the monitor: green, white or amber |
| Persistence | the dots glow for a moment after they go out, as in the original monitor |
| Reset | |

The LED lights while a file loads, a drive motor runs or a disk is in use. `QX10.info` (in
`releases/`) is the information file for the firmware.

## Changes from the Calypso core

- HDMI output on the SiDi128 (`rtl/hdmi_sidi128.sv`, see above).
- Board top (`rtl/qx10_mist_top.sv`) for the four boards, chosen with a macro in each
  `.qsf`: 27 or 50 MHz clock, 6 or 8 bit VGA, I2S or sigma-delta audio. From 27 MHz one PLL
  cannot make 32, 64 and 25.26 MHz together, so the pixel clock is 25.04 MHz on MiST and
  SiDi (0.9 % slower, the picture is the same).
- SDRAM (`rtl/memory.sv`): `SDRAM_CLK` is the memory clock inverted in the DDIO register
  of the pin. The chip sees the commands half a cycle after they leave and its data comes
  half a cycle earlier, so the data is taken on the falling edge and registered on the next
  rising one, where the Calypso core took the pins. Refresh for chips of 8192 rows.
- `sim/run.sh`: testbench of the controller (Icarus Verilog) with a model of the chip (CAS
  latency 2, delays of the pins): the CPU and the GDC write and read, and the video reads
  bursts of 8 words, all compared with a copy of the memory.
- Safe writes to the SD card (`rtl/user_io_sd.v`): no write goes to a drive without an image, and if you change the disk
  while something is being written, the rest does not go to the new one. The order ends with an error, but the
  program can go on with others: better not to change the disk while it works.
- `rtl/u765.sv`: a disk mounted while the other drive works no longer gives errors in it.

## Building

```
git clone --recursive https://github.com/rwmist-devel/QX10_MiST.git
```

Each board has its project in `boards/<board>/` (`qx10_<board>.qpf`):

- Poseidon, SiDi128, SiDi: Quartus Prime Lite 17.0.
- MiST: Quartus II 13.1 (the last one with Cyclone III).

The PLLs (`pll.v` of each board: 32 MHz for the core, 64 MHz for the SDRAM and the pixel
clock) and the `.qsf` files are generated by `tools/mkboards.py`. The timing constraints are
common to every board (`boards/qx10.sdc`).

GitHub Actions (`.github/workflows/build.yml`) compiles the four boards and keeps the
`.rbf` files as an artifact; a `v*` tag also creates a release.

## Credits

- **Manuel Teira (teiram)**: the Epson QX-10 core, the MultiFont card and the tools.
- **Gyorgy Szombathelyi**: the µPD765 (`rtl/u765.sv`).
- **Daniel Wallner and others**: the T80. **Arnim Läuger**: the T48 (the MCS-48 of the MultiFont card).
- **mist-devel**: mist-modules and the MiST firmware.

## Thanks

- To the **[Retro-Wiki](https://www.retrowiki.es) FPGA-dev Team**.
- To **Ron (RetroCripta)**, for his ideas and for testing the builds.

## AI assistance and resources

Parts of this port were developed with the assistance of Claude (Anthropic): code,
simulation and documentation. Access was provided by
[Advanced Computer Trading, S.L.](https://www.actsl.com), which authorised its publication.
Design decisions, integration, hardware testing and the final review were done by the author.

## License

This program is free software: you can redistribute it and/or modify it under the terms of
the GNU General Public License as published by the Free Software Foundation, either version
3 of the License, or (at your option) any later version. See [LICENSE](LICENSE).

Version 3 is needed because the mist-modules files are GPL v3 or later. The top of the
Calypso core and the µPD765 are GPL v2 or later; the other files of the core have no notice
(calypso-ports has no LICENSE file), and third-party files keep their own notices. The ROMs
of the QX-10 belong to their owners.

## Disclaimer

This project is provided "as is", without warranty of any kind. In no event shall the
authors be liable for any damage arising from its use; use it at your own risk.

---

Port by Shaeon (Carlos Palmero).
