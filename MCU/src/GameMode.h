// GameMode.h
// Select the gameplay or bench diagnostic build.

#ifndef DIGIKART_GAMEMODE_H
#define DIGIKART_GAMEMODE_H

#define LAB_DRIVE      0
#define LAB_A6_WIRE    1
#define LAB_MAP_UPLOAD 2

#define LAB_HUD_TEST 3
#ifndef LAB_MODE
#define LAB_MODE LAB_HUD_TEST
#endif

#if LAB_MODE < LAB_DRIVE || LAB_MODE > LAB_HUD_TEST
#error "Select a valid LAB_MODE."
#endif

#endif
