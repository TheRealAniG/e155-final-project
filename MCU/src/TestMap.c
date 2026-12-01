// TestMap.c
// Anirudh Gupta
// anirgupta@hmc.edu
// 11/30/26
// Source file for the test map used during MCU and FPGA integration

#include "RaceMap.h"

// Upper six bits hold the palette ID. Lower two bits hold the terrain.
#define TILE(color_id, terrain) (((color_id) << 2) | (terrain))

#define ASPHALT TILE(0, TERRAIN_TRACK)
#define GRAVEL  TILE(2, TERRAIN_GRAVEL)
#define WALL    TILE(3, TERRAIN_WALL)

// Repeat tile values or whole rows in the array initializer.
#define REPEAT_2(...)  __VA_ARGS__, __VA_ARGS__
#define REPEAT_4(...)  REPEAT_2(__VA_ARGS__), REPEAT_2(__VA_ARGS__)
#define REPEAT_8(...)  REPEAT_4(__VA_ARGS__), REPEAT_4(__VA_ARGS__)
#define REPEAT_16(...) REPEAT_8(__VA_ARGS__), REPEAT_8(__VA_ARGS__)
#define REPEAT_32(...) REPEAT_16(__VA_ARGS__), REPEAT_16(__VA_ARGS__)
#define REPEAT_64(...) REPEAT_32(__VA_ARGS__), REPEAT_32(__VA_ARGS__)

// Top and bottom border rows contain 80 wall tiles each.
#define WALL_ROW REPEAT_64(WALL), REPEAT_16(WALL)

// 1 wall + 78 asphalt + 1 wall
#define TRACK_ROW \
    WALL, REPEAT_64(ASPHALT), REPEAT_8(ASPHALT), \
    REPEAT_4(ASPHALT), REPEAT_2(ASPHALT), WALL

// 1 wall + 8 asphalt + 8 gravel + 62 asphalt + 1 wall
#define GRAVEL_ROW \
    WALL, REPEAT_8(ASPHALT), REPEAT_8(GRAVEL), \
    REPEAT_32(ASPHALT), REPEAT_16(ASPHALT), REPEAT_8(ASPHALT), \
    REPEAT_4(ASPHALT), REPEAT_2(ASPHALT), WALL

const RaceMap test_map = {
    .id = 0,

    // Spawn at (96, 96) facing right.
    .spawn_x = 96,
    .spawn_y = 96,
    .spawn_cos_q8 = 256,
    .spawn_sin_q8 = 0,

    // Left-to-right crossing at X = 144 with 64 <= Y < 128.
    .finish = {
        .axis = GATE_CONSTANT_X,
        .direction = 1,
        .position = 144,
        .span_start = 64,
        .span_end = 128
    },
    .checkpoint_count = 0,

    .tiles = {
        WALL_ROW,  // Row 0

        REPEAT_4(TRACK_ROW), REPEAT_2(TRACK_ROW), TRACK_ROW,  // Rows 1–7
        REPEAT_4(GRAVEL_ROW),                               // Rows 8–11

        // Rows 12–58
        REPEAT_32(TRACK_ROW), REPEAT_8(TRACK_ROW),
        REPEAT_4(TRACK_ROW), REPEAT_2(TRACK_ROW), TRACK_ROW,

        WALL_ROW   // Row 59
    }
};