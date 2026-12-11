# DigiKart

DigiKart is a 2D, top-down time-trial racing game built by **Anirudh Gupta and Thiven Anderson** for Harvey Mudd College’s E155 Microprocessors final project. Players steer with a joystick, control speed with an analog thumb throttle, and race their fastest lap’s ghost on one of three tracks. An STM32L432KC runs the game, and an iCE40UP5K FPGA renders it on a 640 × 480 VGA display at approximately 57.1 Hz.

The [project portfolio repository](https://github.com/TheRealAniG/E155-Project-Portfolio) contains the system diagrams, hardware schematic, and photos of the finished game.

## How to play

| Control | Action |
| --- | --- |
| Joystick left or right | Highlight a track on the home screen or turn the car while racing. |
| Thumb throttle | Accelerate. The amount of travel controls how quickly the car speeds up. |
| Joystick press | Brake. |
| SW2 | Confirm the highlighted track or restart the current attempt. |
| SW3 | Return to the track selection screen. |

1. Choose **Hairpin**, **Stepped**, or **Chicane**, then press **SW2** to load it.
2. Cross the checkered start/finish line in the race direction to start the timer. Pass through all yellow-and-white checkpoints in order and in the race direction, then cross the checkered line again to record a lap.
3. Check the HUD for your last and best times. On later attempts, checkpoint splits tell you how far ahead of or behind your best lap you are, and a ghost car replays that lap.
4. After finishing or pressing **SW2** to restart, release and reapply the throttle to drive away from the spawn point. The game keeps your best time and ghost while you stay in the current track session. Returning to the track selector and starting a new session clears those records.

## Hardware and architecture

![DigiKart system block diagram showing the player controls, MCU, 2.5 MHz SPI link, FPGA, resistor DAC, and VGA monitor](docs/diagrams/system-block-diagram.webp)

- **Controls and MCU.** The E155 development board hosts the STM32L432KC and the UPduino FPGA. The MCU uses a timer-triggered 12-bit ADC scan and DMA to sample both joystick axes and the throttle at 1 kHz. It reads the brake button over GPIO and updates vehicle motion, terrain speed limits, wall collisions, checkpoint timing, and ghost replay at a nominal 1 kHz. [Analog and SPI pin assignments](MCU/src/BoardPins.h) · [Game loop and button pins](MCU/src/RaceGame.c)
- **MCU–FPGA link.** The MCU uses 2.5 MHz SPI in Mode 0. It sends the selected track as an 80 × 60 grid of 8 × 8-pixel tiles, along with gate and spawn data. The FPGA validates A6 commands with CRC-16, reports map upload status over A7, and checks the stored 4,800 tile bytes before publishing the map during vertical blank. During a race, the MCU sends 48-byte display snapshots roughly every 16 ms with car and ghost poses, timing, and splits. [Map upload sequence](docs/diagrams/map-upload.svg) · [MCU packet encoder](MCU/src/FpgaLink.c)
- **FPGA and VGA.** The FPGA renders the animated title screen, track selector, course, rotated car and ghost sprites, and HUD. A PLL generates the 24 MHz pixel clock. The FPGA aligns horizontal and vertical sync with the pixel pipeline and sends four bits per color through an external resistor DAC to the VGA monitor. [FPGA pin constraints](FPGA/radiant/prototype.pdc) · [Sprite pipeline](docs/diagrams/sprite-pipeline.svg)

![FPGA top-level block diagram showing VGA timing, scene and HUD rendering, sync alignment, and registered VGA outputs](docs/diagrams/vga-top.svg)

### Hardware schematic

![DigiKart hardware schematic for the joystick, thumb throttle, and VGA output circuitry](docs/diagrams/hardware-schematic.webp)

## Build and run on hardware

1. Open [the SEGGER Embedded Studio project](MCU/segger_project/final_project_mcu.emProject) to build the MCU firmware. The default build includes the track selector, lap timing, and ghost replay.
2. Open [the Lattice Radiant project](FPGA/radiant/prototype.rdf) to build the UPduino bitstream. The synthesis top is [`fpga_top`](FPGA/rtl/fpga_top.sv).
3. Program the FPGA and flash the STM32. With the controls and VGA monitor connected, reset the MCU after the FPGA is configured. The title screen should appear with the three tracks available for selection.

## Source and verification

| Location | What it contains |
| --- | --- |
| [`MCU/src/`](MCU/src) | C firmware. [`main.c`](MCU/src/main.c) initializes the board, [`RaceGame.c`](MCU/src/RaceGame.c) runs the menu and race loop, [`RaceMap.c`](MCU/src/RaceMap.c) defines the three courses, [`VehiclePhysics.c`](MCU/src/VehiclePhysics.c) updates the car, and [`GhostLap.c`](MCU/src/GhostLap.c) records and replays the best lap. |
| [`FPGA/rtl/`](FPGA/rtl) | SystemVerilog for SPI reception, map storage, VGA timing, and pixel rendering. Start with [`fpga_top.sv`](FPGA/rtl/fpga_top.sv), [`race_scene.sv`](FPGA/rtl/race_scene.sv), and [`race_time_hud.sv`](FPGA/rtl/race_time_hud.sv). |
| [`FPGA/assets/`](FPGA/assets) | Assets used by the FPGA display. |
| [`FPGA/tb/`](FPGA/tb) | FPGA testbenches for SPI, map readback and retry, overlay bounds, and the integrated race display. |

To run the FPGA regression suite from the repository root in PowerShell, use the [Questa regression runner](FPGA/tb/test_spi.ps1). Pass `-Qrun` with the local path to `qrun.exe` if Questa is installed outside the script’s default Radiant directory.

```powershell
.\FPGA\tb\test_spi.ps1
```
