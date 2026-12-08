// STM32L432KC_ADC.h
// Configure ADC1 to scan joystick X, joystick Y, and throttle on TIM6 triggers.

#ifndef STM32L4_ADC_H
#define STM32L4_ADC_H

#include <stdint.h>
#include <stm32l432xx.h>
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_TIM.h"
#include "STM32L432KC_RCC.h"

///////////////////////////////////////////////////////////////////////////////
// Definitions
///////////////////////////////////////////////////////////////////////////////

#include "BoardPins.h"

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Initialize ADC1 for 12-bit analog-to-digital conversion
// Configure the board input pins, start TIM7, calibrate ADC1, and enable the scan sequencer.
void initADC(void);

// Arm ADC1 for timer-triggered conversions
void startADC(void);

#endif
