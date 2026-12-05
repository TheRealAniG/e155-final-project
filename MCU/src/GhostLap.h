#ifndef GHOST_LAP_H
#define GHOST_LAP_H

#include "VehiclePhysics.h"

void ghostStart(const CarState *car);
void ghostSample(unsigned elapsedMs, const CarState *car);
void ghostSaveBest(unsigned elapsedMs, const CarState *car);
bool ghostReplay(unsigned elapsedMs, CarState *pose);

#endif
