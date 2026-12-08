// GhostLap.h
// Ghost lap recording and replay functions.

#ifndef GHOST_LAP_H
#define GHOST_LAP_H

#include "VehiclePhysics.h"

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Begin a new recording at car without overwriting the best lap.
void ghostStart(const CarState * car);
// Record car at elapsedMs if a sample is due.
void ghostSample(unsigned elapsedMs, const CarState * car);
// Save the final car pose at elapsedMs and promote this recording for replay.
void ghostSaveBest(unsigned elapsedMs, const CarState * car);
// On success, fill x, y, and heading for the requested time in the best lap.
bool ghostReplay(unsigned elapsedMs, CarState * pose);

#endif
