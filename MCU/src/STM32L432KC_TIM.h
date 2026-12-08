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

// Enable TIM7 and start its microsecond time base for ADC and SPI delays.
void initDelayTimer(void);

// Start TIMx with one tick per microsecond. Its peripheral clock must already be enabled.
void initTIM(TIM_TypeDef * TIMx);

// Block for us microseconds using initialized TIMx. Overwrites its period and counter.
void delay_micros(TIM_TypeDef * TIMx, uint32_t us);

// Initialize TIM6 to trigger ADC1 at 1 kHz
void initTIM6ADC(void);

// Start TIM6 after configuring the timer, DMA buffer, and ADC trigger.
void startTIM6ADC(void);

// Return one and clear the pending TIM6 update flag, or zero if no update is pending.
int tim6UpdateReady(void);

#endif
