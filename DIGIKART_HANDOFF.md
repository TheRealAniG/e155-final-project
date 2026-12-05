# Digikart handoff for Ani

December 4, 2026 · Branch `mcu-map-physics-splits`

**The hairpin track is driving on hardware. The next milestone is going from the animated title to a choice of two tracks and back without resetting either board.** Both maps are in MCU flash. Firmware currently uploads the hairpin at boot. The stepped circuit has passed a simulated upload and VGA render and still needs a drive test.

## What to pull and flash

| Item | Where it stands |
|---|---|
| Working single-lap hairpin | `d1c6804`. The new map was confirmed working on the board. |
| Digikart title fix | `4a6887d`. Fixed the split-row logic that hid the bottom half of the title. The VGA pixel test and Radiant timing passed. Hardware retest is pending. |
| Second map | `7d4e975`. Adds the stepped circuit and passes one map pointer through upload, physics, and gate detection. The FPGA binary is identical to the title-fix build. |

Run `git fetch origin`, `git switch mcu-map-physics-splits`, then `git pull --ff-only`. For the title retest, flash only [the tracked FPGA bitstream](FPGA/radiant/impl_1/prototype_impl_1.bin) and observe the demo before resetting the MCU to upload the track. For firmware work open [final_project_mcu.emProject](MCU/segger_project/final_project_mcu.emProject) in SEGGER. The race HUD build is the default. [Radiant project](FPGA/radiant/prototype.rdf)

## How the game works today

- **MCU owns gameplay.** It samples steering, throttle, and brake, steps the car at 1 ms, checks terrain and walls, validates crossings in order and direction, and sends pose and race state over SPI about every 16 ms. Asphalt, gravel, and grass cap speed at 150, 95, and 60 px/s. A wall stops the car. [Driving loop](MCU/src/main.c) · [Physics](MCU/src/VehiclePhysics.c)
- **FPGA owns the picture.** It runs the animated title demo, receives the tile map and gate metadata, stores tiles in SPRAM, and renders VGA with the 24 MHz pixel clock. Once a map is active, live display packets drive the car and HUD. Map upload uses BEGIN/DATA/COMMIT with CRC and A7 status polling. A6 command `0x20` carries the live pose and times. [Packet encoder](MCU/src/FpgaLink.c) · [Upload controller](FPGA/rtl/map_upload_controller.sv) · [HUD decoder](FPGA/rtl/race_time_state.sv)
- **One attempt is one flying lap.** The car has room to accelerate before the first forward finish crossing starts the timer. Three ordered checkpoints lead back to the finish. Each split stays visible until the next crossing. The first lap has no reference. Later splits compare against the same fastest completed lap. Finishing updates LAST, promotes BEST and its checkpoint times if faster, and respawns the car. Release and reapply throttle to launch again.
- **Both maps use the same format.** Each has 80×60 eight-pixel tiles, a spawn pose, finish gate and three checkpoints. The uploaded map ID is 1 for the double hairpin and 2 for the stepped circuit. Use the named catalog entries when selecting a map in C. [Map catalog](MCU/src/RaceMap.c) · [Hairpin preview](FPGA/assets/maps/hairpin_preview.png) · [Stepped preview](FPGA/assets/maps/stepped_preview.png)

## Next milestone: title, selection, retry and return

**Suggested division:** MCU owns menu state and button actions. FPGA renders the menu state it receives. Today `main()` uploads immediately and `driveCar()` loops indefinitely. Give the title and selector time to run before starting an upload, and give the driving loop an exit path back to the selector. Agree on the menu SPI message and how the FPGA re-enters the demo after an uploaded race. The current map-display packet is gated on a ready map, so a pre-upload selector needs its own display path.

1. From the animated title, a fresh confirm press opens the selector. Use joystick left/right to highlight a track, confirm to upload, and back to return. Debounce presses and require release so one held button cannot open the menu and choose a track.
2. Start the chosen race only after the MCU sees a successful COMMIT acknowledgment. Preserve the current rolling start and single-lap retry. Give the driver an explicit return-to-selection action.
3. Bench test hairpin → stepped → hairpin without a board reset. Check the spawn, finish, all three checkpoint directions, wall collisions, and which times appear after each switch.

### What the four buttons are wired to

| E155 v4 button | Net | Current role or candidate |
|---|---|---|
| SW0 | FPGA P34 | Currently the design's active-low `reset_n`. Reclaiming it requires changing the RTL and constraints and verifying PLL/reset startup and map reload. |
| SW1 | FPGA P43 | Candidate FPGA-side action. To use it for MCU-owned navigation, return the event over SPI. |
| SW2 | MCU PA4 | Candidate confirm/start, readable directly by firmware. |
| SW3 | MCU PA7 | Candidate back/menu, readable directly by firmware. |

SW0–SW3 are active-low and need internal pull-ups. SW4 is the dedicated MCU reset. SW5 drives the separate FPGA hardware reset net and triggers reconfiguration. **The first selector can use SW2, SW3 and the joystick while keeping SW0 available for the existing reset.** Current gameplay uses PB0/PB1 for the joystick, PA5 for throttle and PA10 for brake. [E155 v4 schematic, pushbuttons at lower left](https://hmc-e155.github.io/assets/doc/E155%20Development%20Board%20Schematic.pdf) · [Board reset behavior](https://hmc-e155.github.io/tutorials/tutorial-posts/dev-board-assembly/) · [Current FPGA pin assignments](FPGA/radiant/prototype.pdc)

## Physical controller for the demo

- Tidy and label the joystick and throttle wiring before mounting them. Leave enough slack to open the box and keep the programming and reset buttons accessible.
- Cut openings in a cardboard box for the joystick and throttle. Check the spacing with the box in hand, then mount both controls so the joystick can move in every direction and the throttle can reach both stops.
- Drive a lap using the finished controller to check that the cardboard clears the controls and the wiring stays connected during play.

## Decision before ghost work: what survives a map change?

Today BEST, LAST and the reference splits live in the running race session. There is no per-map record store or power-off save. **Proposed first pass:** keep one RAM record per map ID. Store the best lap time and its three cumulative checkpoint times together. An unplayed map opens with dashes. Returning to a played map restores its own best. Decide whether LAST clears on selection or restores the previous lap on that map. Starting an attempt always clears the live timer and current split.

Handle power-cycle persistence separately. If it matters for the demo, first agree which data survives: times and splits only, or the matching ghost as well. A saved best time can outlive a RAM-only ghost. Include a map revision in persistent records so an edited course starts with a clean reference.

## Fastest-lap ghost

On `ghost-car_map-select`, the MCU records position and heading from the forward start crossing and plays the best completed lap against that same timer. Two buffers use about 12 KB total. Sampling starts at 32 ms intervals. When a buffer fills, the recorder keeps alternate samples and doubles the interval. Replay interpolates between samples, including the exact finish. The ghost disappears after its recorded finish. The first valid lap or a strictly faster lap promotes the new recording; ties and slower laps preserve the best. Storage currently lasts for the active map session.

The FPGA uses the pale palette and draws the rotatable ghost behind the driver. The display payload remains 48 bytes. Byte 33 enables the ghost, 34–37 carry X/Y and 38–41 carry signed Q8 cosine/sine, all words big-endian. Bytes 42–45 remain available. A6 command and A7 status traffic remain active. The FPGA no longer accepts the old A5 pose-only diagnostics.
