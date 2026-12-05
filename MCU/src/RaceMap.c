// Clockwise double-hairpin circuit. One symbol is one 8x8 upload tile.
#include "RaceMap.h"

#define TILE(color, terrain) (((color) << 2) | (terrain))
#define A TILE(0, TERRAIN_TRACK)
#define G TILE(1, TERRAIN_GRASS)
#define S TILE(2, TERRAIN_GRAVEL)
#define R TILE(3, TERRAIN_WALL)
#define W TILE(4, TERRAIN_WALL)

const RaceMap test_map = {
    .id = 1,
    .spawn_x = 52, .spawn_y = 412,
    .spawn_cos_q8 = 0, .spawn_sin_q8 = -256,
    .finish = {GATE_CONSTANT_Y, -1, 216, 8, 96},
    .checkpoint_count = 3,
    .checkpoints = {
        {GATE_CONSTANT_X,  1, 320,  40, 128},
        {GATE_CONSTANT_Y,  1, 272, 544, 632},
        {GATE_CONSTANT_X, -1, 320, 200, 288}
    },
    .tiles = {
        G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,
        G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,
        G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,
        G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,
        S,S,S,S,S,W,R,R,W,W,R,R,W,W,R,R,W,W,R,S,S,S,S,S,W,W,R,R,W,W,R,R,W,W,R,R,W,W,S,S,S,S,S,R,W,W,R,R,W,W,R,R,W,W,R,R,W,S,S,S,S,S,R,R,W,W,R,R,W,W,R,R,W,W,R,R,S,S,S,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,W,W,R,R,W,W,R,S,S,S,S,S,W,W,R,R,W,W,R,R,W,W,R,R,W,W,S,S,S,S,S,R,W,W,R,R,W,W,R,R,W,W,R,R,W,S,S,S,S,S,R,R,W,W,R,R,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,R,R,W,W,S,S,S,S,S,R,W,W,R,R,W,W,R,R,W,W,R,R,W,W,W,W,W,W,W,W,W,W,W,W,W,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,R,W,W,R,R,W,W,R,R,W,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,
        S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,
        R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,S,A,A,A,A,A,A,A,A,A,A,A,S,G,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,R,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,W,W,R,R,W,W,R,R,S,S,R,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,W,R,R,W,W,R,R,W,W,R,R,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,W,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,R,G,G,G,G,G,G,G,G,G,G,W,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,A,S,
        W,S,S,S,S,S,R,R,W,W,R,R,W,W,R,R,W,W,R,R,S,S,R,R,R,R,R,R,R,R,R,R,R,R,R,G,G,G,G,G,G,G,G,G,G,W,R,R,W,W,R,S,S,S,S,S,W,W,R,R,W,W,R,R,W,W,R,R,R,R,R,R,R,R,R,R,R,R,R,R,
    }
};
