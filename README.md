# Digikart

Digikart is an E155 time-trial racing game on the STM32L432KC and iCE40UP5K. Select Hairpin, Stepped, or Chicane with the joystick and SW2. Cross the finish line to start the timer, pass the checkpoints in order, and finish to record a lap. The fastest lap in the current map session becomes the ghost for the next attempt. SW2 retries the current course and SW3 returns to selection.

## VGA top-level block diagram

![VGA top level showing pixel timing, scene and HUD rendering, sync delay, and registered VGA outputs](docs/diagrams/vga-top.svg)

On each 24 MHz pixel clock, the scene and HUD render the current raster coordinate. Horizontal and vertical sync pass through four delay stages to stay aligned with the pixel. The output register selects the HUD color wherever the HUD is opaque and sends the upper four bits of each selected color channel to the VGA DAC.

- [Map upload and acknowledgment](docs/diagrams/map-upload.svg) follows one course from `MAP_BEGIN` through tile RAM readback and publication at vertical blank.
- [Rotated sprite pipeline](docs/diagrams/sprite-pipeline.svg) follows one screen pixel through four clocks to its palette color and transparency bit.

## Hardware and firmware

- Open [the SEGGER project](MCU/segger_project/final_project_mcu.emProject) for the MCU. [The game loop](MCU/src/main.c) handles input, map upload, checkpoint events, and lap timing. [RaceMap.c](MCU/src/RaceMap.c) contains the track layouts and gate spans. [VehiclePhysics.c](MCU/src/VehiclePhysics.c) and [GhostLap.c](MCU/src/GhostLap.c) handle driving and replay.
- Open [the Radiant project](FPGA/radiant/prototype.rdf) for the FPGA. Its synthesis top is [fpga_top](FPGA/rtl/fpga_top.sv). [The pin constraints](FPGA/radiant/prototype.pdc) identify the 12 MHz reference, SPI bridge signals, VGA outputs, and PLL lock probe.
- The MCU uploads a course once per selection over mode-0 SPI. Each A6 command carries a CRC-16. The FPGA returns the last accepted map operation over A7, verifies the 4,800 stored tile bytes at commit, and publishes the map at vertical blank. The MCU then sends 48-byte display snapshots with player and ghost poses, times, and split information.

## FPGA display path

| Block | Role |
| --- | --- |
| [VGA timing](FPGA/rtl/vga_timing.sv) | Scans 640 × 480 active pixels with 800 × 525 total clocks per frame. The 24 MHz PLL gives a nominal 57.14 Hz refresh. |
| [SPI receiver](FPGA/rtl/spi_game_receiver.sv) and [map controller](FPGA/rtl/map_upload_controller.sv) | Assemble bytes, validate commands, handle retries, and share the single-port tile RAM between upload, verification, and display. |
| [Snapshot decoder](FPGA/rtl/race_time_state.sv) and [HUD](FPGA/rtl/race_time_hud.sv) | Decode a completed display snapshot during vertical blank and render the title, menu, lap time, split, and previous/best times. |
| [Scene compositor](FPGA/rtl/race_scene.sv) | Selects the demo or uploaded tile background and layers the finish, ghost, player, and overhead arches. The top level overlays the HUD. |
| [Arch painter](FPGA/rtl/map_overlay_renderer.sv) | Paints checkpoint spans into the next scanline buffer while VGA reads the current one. |
| [Sprite renderer](FPGA/rtl/car_sprite.sv) | Pipelines pixel offsets, rotation products, texture coordinates, and bitmap lookup. Two instances use the same bitmap asset with different palettes. |

[FPGA testbenches](FPGA/tb) cover SPI, map readback and retry, overlay bounds, sprite timing, and the integrated selector and race display. [The SPI regression runner](FPGA/tb/test_spi.ps1) runs the transport, map, HUD-state, and integrated display benches with Questa.
