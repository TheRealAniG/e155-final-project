// STM32L432KC_DMA.h
// Header for DMA functions

#ifndef STM32L4_DMA_H
#define STM32L4_DMA_H

#include <stdint.h>
#include <stm32l432xx.h>
#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_RCC.h"
#include "STM32L432KC_ADC.h"
#include "STM32L432KC_TIM.h"

// Number of ADC channels
#define ADC_NUM_CHANNELS 3

// Buffer for ADC conversion results
extern volatile uint16_t adcValues[ADC_NUM_CHANNELS];

// Initialize DMA1 for ADC1 transfers
void initDMA(void);

#endif
