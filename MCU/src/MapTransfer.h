// MapTransfer.h
// Map upload and FPGA link diagnostics.

#ifndef DIGIKART_MAPTRANSFER_H
#define DIGIKART_MAPTRANSFER_H

#include <stdbool.h>
#include "GameMode.h"
#include "RaceMap.h"

#if LAB_MODE == LAB_MAP_UPLOAD || LAB_MODE == LAB_HUD_TEST
// Send map and wait for its commit acknowledgment. Return true when ready.
bool uploadMap(const RaceMap * map);
#endif
#if LAB_MODE == LAB_HUD_TEST
// Read FPGA status and save its error byte for debugger inspection.
void pollDisplayStatus(void);
#endif
#if LAB_MODE == LAB_A6_WIRE
// Send one zero-filled tile chunk and record the result for the debugger.
void runWireTest(void);
#endif

#endif
