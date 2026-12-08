// STM32L432KC_TIM.h
// Generate the ADC scan trigger with TIM6 and microsecond delays with TIM7.

#ifndef STM32L4_TIM_H
#define STM32L4_TIM_H

#include <stdint.h>
#include <stm32l432xx.h> // CMSIS device library include
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_RCC.h"

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

void initTIM(TIM_TypeDef * TIMx);

void delay_micros(TIM_TypeDef * TIMx, uint32_t us);

// Initialize TIM6 to trigger ADC1 at 1 kHz
void initTIM6ADC(void);

void startTIM6ADC(void);

int tim6UpdateReady(void);

#endif
