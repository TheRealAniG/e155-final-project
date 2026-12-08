// STM32L432KC_RCC.h
// Configure the PLL and select the system clock.

#ifndef STM32L4_RCC_H
#define STM32L4_RCC_H

#include <stdint.h>
#include <stm32l432xx.h>

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// With the reset MSI clock configuration, start the 80 MHz PLL. Skip an active PLL system clock.
void configurePLL(void);
// After configureFlash(), select the PLL and refresh SystemCoreClock.
void configureClock(void);

#endif
