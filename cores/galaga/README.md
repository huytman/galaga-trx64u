# Galaga for the TRX64 MultiCore (Commodore 64 Ultimate)

Dar's Galaga machine (MiSTer Arcade-Galaga) with an upright picture on HDMI. **State:** experimental. 0.2.1 is played on a C64 Ultimate (XC7A50T, HDMI): game, sound, Reset, the saved high scores and USB gamepads work.
Licences and changes to the upstream files: `rtl/NOTICE`.

## The ROM image

The core has no ROM. How to make `galaga.rom` from your own MAME files and where it goes: [ROM (not included)](../../README.md#rom-not-included).

## High scores

The five best scores and names are kept in `galaga.hi` in the core's folder `saves/` (51 bytes, the format of the MiSTer core's score file). They go into the game when its start-up test is over and are saved a few seconds after they change, and before a reset, a power-off or the way back to the host. Delete the file while the core is not running to start from the factory scores.

## Controls

| | Keyboard | Joystick, port 1 or 2 | USB pad |
|---|---|---|---|
| Left, right | `,` and `.` | left, right | left, right |
| Fire | SPACE | fire | lower face button |
| Coin | 5 or F7 | | Select |
| Start 1, 2 players | 1, 2 | | Start (1 player) |

A C64 joystick has no coin or start button: use the keyboard for those. Tried on a C64 Ultimate: a standard C64 joystick, and an 8BitDo Ultimate 2C gamepad on its USB cable.
Other pads may need "Map buttons" in the menu.

Two players take turns, as on the upright cabinet; every stick and pad works for whoever's turn it is.
The core's hotkeys need CTRL. The DIP switches are in the menu under GALAGA (they count from the next reset), "Rotate picture" is under Video.

## How it works

- `galaga_clk18.v`: the machine keeps both edges of a real 18 MHz clock, from a PLL behind the 100 MHz `cpu_clk` (x 9 / 50). `galaga_clk18.xdc` cuts it off from the other clocks.
- `galaga_hs.v`: the app reads and writes the score table in the machine's RAM, a byte at a time (HSADDR, HSDATA, HSBUSY).
- `galaga_romwin.v`: the app writes the image through the DMA window in 8 KB pieces; the CRC32 of what arrived (ROMCRC) proves it, as the machine cannot be read back.
- `galaga_rotw.v`: 288 x 288 RGB565, four buffers in the DDR2. Eight lines are collected, so that every write is a full word of 8 pixels, turned or not.
- `galaga_inputs.v`, `galaga_audio.v`, `galaga_regs.v`: controls, sound (without its constant part), registers (`app/gateware.toml`).

The machine runs at 59.2 Hz. HDMI is the target; the picture on the A/V port is best effort, as 288 lines do not fit its 60 Hz window.

## Checks

    ci/lint.sh core:galaga
    python3 -m unittest discover -s tests -p 'test_*.py'
    python3 romtool/test_make_galaga_rom.py
    cores/galaga/sim/run.sh ~/simwork/all roms/galaga.rom

Build: `tools/build_core.sh galaga --stop synth` for size and first timing, then `tools/build_local.sh galaga` (docs/upstream/build-local.md; needs the Vivado 2024.1 image).
