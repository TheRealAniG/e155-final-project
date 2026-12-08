// STM32L432KC_FLASH.h
// Set flash latency and prefetch before switching to the 80 MHz system clock.

#ifndef STM32L4_FLASH_H
#define STM32L4_FLASH_H

#include <stdint.h>
#include <stm32l432xx.h>

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Enable prefetch and select four wait states before raising the system clock.
void configureFlash(void);

#endif
