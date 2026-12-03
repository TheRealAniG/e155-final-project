// RaceMap.c
// Rectangle demo map from FPGA/assets/maps/rectangle.mem.
// Each 16-pixel demo tile becomes a 2x2 block of 8-pixel upload tiles.

#include "RaceMap.h"

#define TILE(color_id, terrain) (((color_id) << 2) | (terrain))

#define ASPHALT TILE(0, TERRAIN_TRACK)
#define GRASS   TILE(1, TERRAIN_GRASS)
#define GRAVEL  TILE(2, TERRAIN_GRAVEL)
#define WALL    TILE(5, TERRAIN_WALL)  // Blue for both demo wall colors.

#define PAIR(tile) tile, tile
#define REPEAT_2(...)  __VA_ARGS__, __VA_ARGS__
#define REPEAT_4(...)  REPEAT_2(__VA_ARGS__), REPEAT_2(__VA_ARGS__)
#define REPEAT_8(...)  REPEAT_4(__VA_ARGS__), REPEAT_4(__VA_ARGS__)
#define REPEAT_16(...) REPEAT_8(__VA_ARGS__), REPEAT_8(__VA_ARGS__)
#define REPEAT_32(...) REPEAT_16(__VA_ARGS__), REPEAT_16(__VA_ARGS__)

#define GRASS_ROW \
    REPEAT_32(PAIR(GRASS)), REPEAT_8(PAIR(GRASS))

#define WALL_ROW \
    PAIR(GRASS), REPEAT_32(PAIR(WALL)), REPEAT_4(PAIR(WALL)), \
    REPEAT_2(PAIR(WALL)), PAIR(GRASS)

#define GRAVEL_ROW \
    PAIR(GRASS), PAIR(WALL), REPEAT_32(PAIR(GRAVEL)), REPEAT_4(PAIR(GRAVEL)), \
    PAIR(WALL), PAIR(GRASS)

#define STRAIGHT_ROW \
    PAIR(GRASS), PAIR(WALL), PAIR(GRAVEL), REPEAT_32(PAIR(ASPHALT)), \
    REPEAT_2(PAIR(ASPHALT)), PAIR(GRAVEL), PAIR(WALL), PAIR(GRASS)

#define INNER_GRAVEL_ROW \
    PAIR(GRASS), PAIR(WALL), PAIR(GRAVEL), REPEAT_4(PAIR(ASPHALT)), \
    REPEAT_2(PAIR(ASPHALT)), REPEAT_16(PAIR(GRAVEL)), REPEAT_4(PAIR(GRAVEL)), \
    REPEAT_2(PAIR(GRAVEL)), REPEAT_4(PAIR(ASPHALT)), REPEAT_2(PAIR(ASPHALT)), \
    PAIR(GRAVEL), PAIR(WALL), PAIR(GRASS)

#define INFIELD_ROW \
    PAIR(GRASS), PAIR(WALL), PAIR(GRAVEL), REPEAT_4(PAIR(ASPHALT)), \
    REPEAT_2(PAIR(ASPHALT)), PAIR(GRAVEL), REPEAT_16(PAIR(GRASS)), \
    REPEAT_4(PAIR(GRASS)), PAIR(GRAVEL), REPEAT_4(PAIR(ASPHALT)), \
    REPEAT_2(PAIR(ASPHALT)), PAIR(GRAVEL), PAIR(WALL), PAIR(GRASS)

const RaceMap test_map = {
    .id = 0,
    .spawn_x = 96,
    .spawn_y = 96,
    .spawn_cos_q8 = 256,
    .spawn_sin_q8 = 0,

    .finish = {
        .axis = GATE_CONSTANT_X,
        .direction = 1,
        .position = 320,
        .span_start = 48,
        .span_end = 144
    },
    .checkpoint_count = 3,
    .checkpoints = {
        {
            .axis = GATE_CONSTANT_Y,
            .direction = 1,
            .position = 240,
            .span_start = 496,
            .span_end = 592
        },
        {
            .axis = GATE_CONSTANT_X,
            .direction = -1,
            .position = 320,
            .span_start = 336,
            .span_end = 432
        },
        {
            .axis = GATE_CONSTANT_Y,
            .direction = -1,
            .position = 240,
            .span_start = 48,
            .span_end = 144
        }
    },
    .tiles = {
        REPEAT_2(GRASS_ROW),                               // Rows 0–1
        REPEAT_2(WALL_ROW),                                // Rows 2–3
        REPEAT_2(GRAVEL_ROW),                              // Rows 4–5
        REPEAT_8(STRAIGHT_ROW), REPEAT_4(STRAIGHT_ROW),      // Rows 6–17
        REPEAT_2(INNER_GRAVEL_ROW),                        // Rows 18–19
        REPEAT_16(INFIELD_ROW), REPEAT_4(INFIELD_ROW),      // Rows 20–39
        REPEAT_2(INNER_GRAVEL_ROW),                        // Rows 40–41
        REPEAT_8(STRAIGHT_ROW), REPEAT_4(STRAIGHT_ROW),      // Rows 42–53
        REPEAT_2(GRAVEL_ROW),                              // Rows 54–55
        REPEAT_2(WALL_ROW),                                // Rows 56–57
        REPEAT_2(GRASS_ROW)                                // Rows 58–59
    }
};
