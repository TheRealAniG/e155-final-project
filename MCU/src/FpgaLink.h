// FpgaLink.h
// Anirudh Gupta
// anirgupta@hmc.edu
// 12/02/26
// Interface for MCU-to-FPGA car pose and map packets.

#ifndef FPGA_LINK_H
#define FPGA_LINK_H

#include <stddef.h>
#include <stdint.h>

#include "RaceMap.h"

///////////////////////////////////////////////////////////////////////////////
// Definitions
///////////////////////////////////////////////////////////////////////////////

#define FPGA_MAP_CHUNK_MAX  128
#define FPGA_MAP_PACKET_MAX 139

// Racing fields used by the HUD board test. Split time is an absolute delta against
// the map record. Use UINT8_MAX / UINT32_MAX until the first crossing.
typedef struct {
  uint8_t mapId, nextGate, splitGate;
  int16_t x, y, cosQ8, sinQ8;
  uint32_t elapsedMs, splitMs;
  uint16_t eventSeq;
  uint16_t completedLaps;
  uint32_t lastLapMs, bestLapMs;
  uint8_t running, ahead, ghostVisible;
  uint16_t ghostX, ghostY;
  int16_t ghostCos, ghostSin;
} FpgaRaceDisplay;

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Encode and send one A5 car pose.
void fpgaSendCarState(int16_t x, int16_t y, int16_t cosQ8, int16_t sinQ8);

// Zero closes the selector. Slots 1..3 show and highlight that choice.
void fpgaSendMapSelection(uint8_t slot);

void fpgaSendRaceDisplay(uint16_t sequence, const FpgaRaceDisplay * state);

// The A6 builders return the encoded length, or 0 for invalid input.
size_t fpgaBuildMapBeginPacket(uint8_t * packet, size_t capacity, uint16_t sequence,
                               const RaceMap * map);

// tiles points to the first byte of the chunk.
// offset is the chunk's starting index in the full map.
size_t fpgaBuildMapDataPacket(uint8_t * packet, size_t capacity, uint16_t sequence, uint16_t offset,
                              const uint8_t * tiles, uint8_t count);

size_t fpgaBuildMapCommitPacket(uint8_t * packet, size_t capacity, uint16_t sequence);

#endif // FPGA_LINK_H
