// RaceMap.h
// Anirudh Gupta
// anirgupta@hmc.edu
// 11/30/26
// Map dimensions, terrain types, and race gate definitions.

#ifndef RACE_MAP_H
#define RACE_MAP_H

#include <stdint.h>

///////////////////////////////////////////////////////////////////////////////
// Definitions
///////////////////////////////////////////////////////////////////////////////

#define MAP_WIDTH_TILES     80
#define MAP_HEIGHT_TILES    60
#define MAP_TILE_SIZE_PX    8
#define MAP_TILE_COUNT      (MAP_WIDTH_TILES * MAP_HEIGHT_TILES)
#define MAP_MAX_CHECKPOINTS 8

// Terrain occupies the lower two bits of each tile byte.
typedef enum {
  TERRAIN_TRACK = 0,
  TERRAIN_GRAVEL = 1,
  TERRAIN_GRASS = 2,
  TERRAIN_WALL = 3
} TerrainType;

#define GATE_CONSTANT_X 0 // Vertical gate, span along Y
#define GATE_CONSTANT_Y 1 // Horizontal gate, span along X

typedef struct {
  uint8_t axis;
  int8_t direction;    // +1 toward increasing coordinates, -1 toward decreasing
  uint16_t position;   // Fixed X or Y coordinate in pixels
  uint16_t span_start; // Inclusive, along the other axis
  uint16_t span_end;   // Exclusive, along the other axis
} RaceGate;

typedef struct {
  uint8_t id;

  int16_t spawn_x;
  int16_t spawn_y;
  int16_t spawn_cos_q8;
  int16_t spawn_sin_q8;

  RaceGate finish;
  uint8_t checkpoint_count;
  RaceGate checkpoints[MAP_MAX_CHECKPOINTS];

  uint8_t tiles[MAP_TILE_COUNT]; // Index = row * MAP_WIDTH_TILES + column
} RaceMap;

enum { MAP_HAIRPIN, MAP_STEPPED, MAP_CHICANE, RACE_MAP_COUNT };
///////////////////////////////////////////////////////////////////////////////
// Global variables
///////////////////////////////////////////////////////////////////////////////

extern const RaceMap raceMaps[RACE_MAP_COUNT];

#endif // RACE_MAP_H
