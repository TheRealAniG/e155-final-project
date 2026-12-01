# Scanline overlay and remaining resource budget

The uploaded-map checkpoint renderer now paints the next scanline using one
shared rectangle engine. It replaces eight parallel pixel geometry engines and
the large bank of precomputed bounds. The SPI protocol and renderer's one-clock
pixel latency are unchanged.

## Storage and scheduling

- Each line contains 640 two-bit overlay pixels: transparent, white beam,
  yellow beam, or dark post. The finish checker remains a separate rectangle.
- Two banks alternate by row parity. Each word contains 32 pixels in two
  32-bit color planes. This permits one masked update to paint 32 pixels.
- The logical buffers contain 320 bytes. The inferred memory is 64 words by
  64 bits, including unused padding. Radiant duplicates it to support two
  independent read ports plus writes, using eight physical EBRs. No RAM
  initialization or reset is needed.
- Port A reads and writes painter words; independent port B supplies VGA.
  Row tags and valid bits hide uninitialized or stale rows.
- Metadata load invalidates both banks and prepares row zero while the display
  is blank. At x=0 of each active line, preparation starts for the following
  line. Row 479 prepares row zero for the next frame.
- Clear 20 words, then paint checkpoints from highest ID to lowest. Each gate
  paints its beam before its two posts. Earlier checkpoints retain priority,
  posts cover beams, and every rectangle clips to the viewport.
- Rectangle arithmetic, clipping, and control decisions use separate clock
  stages to break the failing geometry-to-state setup path.
- Each word update takes two clocks. A conservative upper bound is 485 clocks:
  20 clear clocks + eight gates times (one gate selection + three rectangle
  stages per rectangle (nine clocks total) + two clocks times at most 24
  words) + one completion clock.
  This fits even a 640-clock visible-only test raster; hardware provides 800.

## Future features

| Feature | Resource pressure | Preferred approach |
|---|---|---|
| Lap and split display | State registers, glyph lookup, text selection | Keep timing and gate decisions on MCU; latch supplied display values at frame boundaries. Share one font ROM and text engine. |
| Leaderboard | Stored rows and selection logic; sorting can add comparisons | MCU supplies ordered entries. Store compact display fields rather than separate renderers per row. |
| Ghost car | Another inverse rotation pipeline, multipliers, bitmap reads, color priority | Share sprite artwork where memory ports permit. Consider a simpler outline or fixed-heading marker if resources become tight. |
| Ghost recording/playback | Potentially large sample memory and interpolation arithmetic | MCU stores history and transmits the current ghost pose. FPGA holds only the current display state. |
| Additional maps | RAM capacity | Retain one FPGA tile map; MCU stores other tracks and uploads the selected map. |
| More overlays | Parallel comparators and pixel color selection | Add spans to the shared painter only after checking its line deadline. |

The last report before this scanline change used 5,905/5,280 LUTs, 18/30 EBRs,
and four DSPs. Its existing car sprite used 332 LUTs and four DSPs; duplicating
that pipeline for a ghost could consume the other four DSPs on this device,
plus additional logic and storage. These are baseline measurements, not a
prediction of the new build. The first scanline build mapped to 4,343 LUTs,
29 EBRs, and four DSPs. The overlay itself used 869 LUTs and eight EBRs.
The 24 MHz setup check failed by 4.553 ns through rectangle geometry and
control, prompting the added preparation pipeline. The memory duplication
and changes in other memory mappings explain why the earlier 22-EBR estimate
was too low. Obtain a new Map and timing report for the pipelined revision
before deciding the remaining feature budget.

The next routed build used 4,311 LUTs and 29 EBRs. The overlay pipeline no
longer appeared among the failing endpoints; two SPI pose-register enables
failed, with worst slack -1.077 ns. A5 pose acceptance now uses its own
validation enable instead of the shared A5/A6/A7 error mux, removing A6 length
arithmetic from the pose enable cone. Recheck routed timing for this revision.

## Verification

Run `tb/test_spi.ps1`. The overlay oracle checks two complete rasters against
independent signed geometry, including edge clipping, overlap priority,
metadata reload/restart, and eight coincident long beams with visible posts.
It rejects missed row deadlines and preparation lasting over 600 clocks.
The scene oracle checks two complete frames with rotating sprite poses.
The top-level test checks real VGA timing and an SPI-uploaded map, alongside
transport, upload/retry, CRC, and pose regression tests.
