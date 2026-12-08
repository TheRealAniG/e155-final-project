// STM32L432KC_ADC.c
// Configure ADC1 to scan joystick X, joystick Y, and throttle on TIM6 triggers.
// Call initADC first, then arm DMA and ADC before starting TIM6.

#include "STM32L432KC_ADC.h"

static void prepareInputs(void) {
  // Enable both GPIO ports before setting the analog pin modes.
  gpioEnable(ADC_GPIO_PORT_1);
  gpioEnable(ADC_GPIO_PORT_2);

  // Configure analog input pins
  pinMode(ADC_FIRST_PIN, GPIO_ANALOG);
  pinMode(ADC_SECOND_PIN, GPIO_ANALOG);
  pinMode(ADC_THIRD_PIN, GPIO_ANALOG);

  // Enable ADC peripheral clock
  RCC->AHB2ENR |= RCC_AHB2ENR_ADCEN;

  // Configure ADC clock to HCLK / 4 (20 MHz)
  ADC1_COMMON->CCR &= ~ADC_CCR_CKMODE;
  ADC1_COMMON->CCR |= (0b11 << ADC_CCR_CKMODE_Pos);
}

static void powerUpADC(void) {
  // Exit ADC deep-power-down mode
  ADC1->CR &= ~ADC_CR_DEEPPWD;

  // Enable ADC voltage regulator
  ADC1->CR |= ADC_CR_ADVREGEN;

  // Wait for ADC voltage regulator to stabilize
  delay_micros(TIM7, 30);

  // Select single-ended calibration
  ADC1->CR &= ~ADC_CR_ADCALDIF;

  // Start ADC calibration
  ADC1->CR |= ADC_CR_ADCAL;

  // Wait for calibration to complete
  while (ADC1->CR & ADC_CR_ADCAL)
    ;

  // Wait at least 4 ADC clock cycles after calibration
  delay_micros(TIM7, 2);

  // Clear ADC ready flag
  ADC1->ISR = ADC_ISR_ADRDY;

  // Enable ADC
  ADC1->CR |= ADC_CR_ADEN;

  // Wait for ADC to be ready
  while (!(ADC1->ISR & ADC_ISR_ADRDY))
    ;
}

static void configureScan(void) {
  // Configure ADC for 12-bit resolution
  ADC1->CFGR &= ~ADC_CFGR_RES;

  ADC1->SMPR2 &= ~ADC_FIRST_SAMPLE_MASK;
  ADC1->SMPR2 |= (0b110 << ADC_FIRST_SAMPLE_POS);

  ADC1->SMPR2 &= ~ADC_SECOND_SAMPLE_MASK;
  ADC1->SMPR2 |= (0b110 << ADC_SECOND_SAMPLE_POS);

  ADC1->SMPR2 &= ~ADC_THIRD_SAMPLE_MASK;
  ADC1->SMPR2 |= (0b110 << ADC_THIRD_SAMPLE_POS);

  // DMA stores each scan in rank order: joystick X, joystick Y, then throttle.
  ADC1->SQR1 &= ~ADC_SQR1_L;
  ADC1->SQR1 |= (0b0010 << ADC_SQR1_L_Pos);

  ADC1->SQR1 &= ~ADC_SQR1_SQ1;
  ADC1->SQR1 |= (ADC_FIRST_CHANNEL << ADC_SQR1_SQ1_Pos);

  ADC1->SQR1 &= ~ADC_SQR1_SQ2;
  ADC1->SQR1 |= (ADC_SECOND_CHANNEL << ADC_SQR1_SQ2_Pos);

  ADC1->SQR1 &= ~ADC_SQR1_SQ3;
  ADC1->SQR1 |= (ADC_THIRD_CHANNEL << ADC_SQR1_SQ3_Pos);

  // Disable continuous conversion mode
  ADC1->CFGR &= ~ADC_CFGR_CONT;

  // Select TIM6_TRGO as ADC trigger source
  ADC1->CFGR &= ~ADC_CFGR_EXTSEL;
  ADC1->CFGR |= (0b1101 << ADC_CFGR_EXTSEL_Pos);

  // Enable rising-edge triggering
  ADC1->CFGR &= ~ADC_CFGR_EXTEN;
  ADC1->CFGR |= (0b01 << ADC_CFGR_EXTEN_Pos);

  // Enable ADC DMA requests
  ADC1->CFGR |= ADC_CFGR_DMAEN;

  // Enable circular DMA request mode
  ADC1->CFGR |= ADC_CFGR_DMACFG;
}

void initADC(void) {
  prepareInputs();
  initDelayTimer();
  powerUpADC();
  configureScan();
}

void startADC(void) {
  ADC1->CR |= ADC_CR_ADSTART;
}
