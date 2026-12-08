// GhostLap.h
// Ghost lap recording and replay functions.

#ifndef GHOST_LAP_H
#define GHOST_LAP_H

#include "VehiclePhysics.h"

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

void ghostStart(const CarState * car);
void ghostSample(unsigned elapsedMs, const CarState * car);
void ghostSaveBest(unsigned elapsedMs, const CarState * car);
// On success, fill x, y, and heading for the requested time in the best lap.
bool ghostReplay(unsigned elapsedMs, CarState * pose);

#endif
