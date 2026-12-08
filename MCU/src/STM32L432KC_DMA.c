// STM32L432KC_DMA.c
// Stream ADC1 scans into a circular three-channel buffer.
// Call initDMA before arming ADC1 to receive one halfword per conversion.

#include "STM32L432KC_DMA.h"

volatile uint16_t adcValues[ADC_NUM_CHANNELS];

void initDMA(void) {
  // Enable DMA1 peripheral clock
  RCC->AHB1ENR |= RCC_AHB1ENR_DMA1EN;

  // Disable DMA1 Channel 1 before configuration
  DMA1_Channel1->CCR &= ~DMA_CCR_EN;

  // Read every conversion from ADC1->DR and advance one buffer slot per result.
  DMA1_Channel1->CPAR = (uint32_t)&ADC1->DR;
  DMA1_Channel1->CMAR = (uint32_t)adcValues;
  DMA1_Channel1->CNDTR = ADC_NUM_CHANNELS;
  DMA1_Channel1->CCR &= ~DMA_CCR_DIR;
  DMA1_Channel1->CCR &= ~DMA_CCR_PINC;
  DMA1_Channel1->CCR |= DMA_CCR_MINC;

  // Each ADC result occupies one halfword in memory.
  DMA1_Channel1->CCR &= ~DMA_CCR_PSIZE;
  DMA1_Channel1->CCR |= (0b01 << DMA_CCR_PSIZE_Pos);
  DMA1_Channel1->CCR &= ~DMA_CCR_MSIZE;
  DMA1_Channel1->CCR |= (0b01 << DMA_CCR_MSIZE_Pos);

  // After the throttle reading, wrap to the joystick X slot for the next scan.
  DMA1_Channel1->CCR |= DMA_CCR_CIRC;

  // Set DMA Channel 1 priority to high
  DMA1_Channel1->CCR &= ~DMA_CCR_PL;
  DMA1_Channel1->CCR |= (0b10 << DMA_CCR_PL_Pos);

  // Select ADC1 as the request source for DMA1 Channel 1
  DMA1_CSELR->CSELR &= ~DMA_CSELR_C1S;

  // Enable DMA1 Channel 1
  DMA1_Channel1->CCR |= DMA_CCR_EN;
}
