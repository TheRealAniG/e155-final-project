// VehiclePhysics.c
// Source code for vehicle physics functions

#include "VehiclePhysics.h"
#include <math.h>

// Vehicle physics constants
#define MAX_SPEED       187.5f  // Maximum speed (pixels/s)
#define ACCELERATION    100.0f  // Acceleration (pixels/s^2)
#define BRAKE_DECEL     250.0f  // Braking deceleration (pixels/s^2)
#define DRAG_DECEL      46.0f   // Coasting deceleration (pixels/s^2)
#define TURN_RATE       2.5f    // Maximum turning rate (rad/s)

#define PI              3.14159265f

// Initialize vehicle state
void initVehiclePhysics(CarState *car, float startX, float startY, float startHeading) {
    car->x = startX;
    car->y = startY;
    car->speed = 0.0f;
    car->heading = startHeading;
}

// Update vehicle physics
static void drive(CarState *car, const ControlInputs *inputs, float dt, float speedLimit) {

    // Update heading based on joystick steering
    car->heading += inputs->steering * TURN_RATE * dt;

    // Keep heading between -PI and PI
    if (car->heading > PI) {
        car->heading -= 2.0f * PI;
    } else if (car->heading < -PI) {
        car->heading += 2.0f * PI;
    }

    // Update speed based on throttle and braking
    if (inputs->brakePressed) {
        car->speed -= BRAKE_DECEL * dt;
    } else if (inputs->throttle > 0.05f) {
        car->speed += inputs->throttle * ACCELERATION * dt;
    } else {
        car->speed -= DRAG_DECEL * dt;
    }

    // Limit speed between 0 and MAX_SPEED
    if (car->speed < 0.0f) {
        car->speed = 0.0f;
    } else if (car->speed > speedLimit) {
        car->speed = speedLimit;
    }

    // Update position based on speed and heading
    car->x += car->speed * cosf(car->heading) * dt;
    car->y += car->speed * sinf(car->heading) * dt;
}

void updateVehiclePhysics(CarState *car, const ControlInputs *inputs, float dt) {
    drive(car, inputs, dt, MAX_SPEED);
}

// A small axis-aligned footprint approximates the opaque center of the sprite.
static bool blocked(const RaceMap *map, float x, float y) {
    const float half = 6.0f;
    if (x-half < 0 || y-half < 0 || x+half >= MAP_WIDTH_TILES*MAP_TILE_SIZE_PX ||
        y+half >= MAP_HEIGHT_TILES*MAP_TILE_SIZE_PX) return true;
    for (int row=(int)(y-half)/MAP_TILE_SIZE_PX; row<=(int)(y+half)/MAP_TILE_SIZE_PX; ++row)
        for (int col=(int)(x-half)/MAP_TILE_SIZE_PX; col<=(int)(x+half)/MAP_TILE_SIZE_PX; ++col)
            if ((map->tiles[row*MAP_WIDTH_TILES+col] & 3u) == TERRAIN_WALL) return true;
    return false;
}

void updateMapPhysics(CarState *car, const ControlInputs *inputs, float dt, const RaceMap *map) {
    float x = car->x, y = car->y;
    // The drive loop starts at map spawn and advances one millisecond per step.
    if (blocked(map,x,y)) { car->speed=0; return; }
    unsigned terrain = map->tiles[((int)y/MAP_TILE_SIZE_PX)*MAP_WIDTH_TILES +
                                  (int)x/MAP_TILE_SIZE_PX] & 3u;
    float limit = terrain == TERRAIN_GRASS ? 60.0f : terrain == TERRAIN_GRAVEL ? 95.0f : MAX_SPEED;
    drive(car, inputs, dt, limit);
    if (blocked(map,car->x,car->y)) {
        car->x=x; car->y=y; car->speed=0;
    }
}

bool crossedGate(const RaceGate *gate, float x0, float y0, float x1, float y1) {
    bool vertical = gate->axis == GATE_CONSTANT_X;
    float from = vertical ? x0 : y0, to = vertical ? x1 : y1;
    float pos = gate->position;
    if (gate->direction > 0 ? !(from < pos && to >= pos) : !(from > pos && to <= pos))
        return false;
    float t = (pos-from)/(to-from);
    float along = vertical ? y0+t*(y1-y0) : x0+t*(x1-x0);
    return along >= gate->span_start && along < gate->span_end;
}
