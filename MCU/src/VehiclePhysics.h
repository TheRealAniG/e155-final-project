// VehiclePhysics.h
// Header for vehicle physics functions

#ifndef VEHICLE_PHYSICS_H
#define VEHICLE_PHYSICS_H

#include "InputProcessing.h"
#include "RaceMap.h"

///////////////////////////////////////////////////////////////////////////////
// Definitions
///////////////////////////////////////////////////////////////////////////////

// Current vehicle state
typedef struct {
  float x;       // Horizontal position (pixels)
  float y;       // Vertical position (pixels)
  float speed;   // Forward speed (pixels/second)
  float heading; // Vehicle orientation (radians)
} CarState;

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Initialize vehicle position and orientation
void initVehiclePhysics(CarState * car, float startX, float startY, float startHeading);

// Update vehicle position, speed, and heading
void updateVehiclePhysics(CarState * car, const ControlInputs * inputs, float dt);
// Advance car by dt seconds using inputs, terrain speed limits, and wall collisions.
void updateMapPhysics(CarState * car, const ControlInputs * inputs, float dt, const RaceMap * map);
// Return true when the segment from (x0,y0) to (x1,y1) crosses gate in its allowed direction.
bool crossedGate(const RaceGate * gate, float x0, float y0, float x1, float y1);

#endif
