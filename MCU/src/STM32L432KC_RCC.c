// STM32L432KC_RCC.c
// Configure the PLL and select the system clock.
// Call at reset with the 4 MHz MSI selected and flash latency already configured.

#include "STM32L432KC_RCC.h"

void configurePLL(void) {
  // The 4 MHz MSI feeds PLLR: (4 MHz / 2) * 80 / 2 = 80 MHz.

  // Reconfiguration is only permitted while the PLL is not the system clock.
  if ((RCC->CFGR & RCC_CFGR_SWS) == RCC_CFGR_SWS_PLL) {
    return;
  }
  RCC->CR &= ~RCC_CR_PLLON;
  while (RCC->CR & RCC_CR_PLLRDY) {
    // Wait until the configuration registers are writable.
  }

  // Replace the source and divider fields even if a prior PLL configuration exists.
  uint32_t config = RCC->PLLCFGR;
  config &= ~(RCC_PLLCFGR_PLLSRC | RCC_PLLCFGR_PLLM | RCC_PLLCFGR_PLLN | RCC_PLLCFGR_PLLR);
  config |= RCC_PLLCFGR_PLLSRC_MSI | _VAL2FLD(RCC_PLLCFGR_PLLM, 1u) |
            _VAL2FLD(RCC_PLLCFGR_PLLN, 80u) | RCC_PLLCFGR_PLLREN;
  RCC->PLLCFGR = config;

  // Enable PLLCLK output

  // Enable PLL and wait until it's locked
  RCC->CR |= RCC_CR_PLLON;
  while (_FLD2VAL(RCC_CR_PLLRDY, RCC->CR) == 0)
    ;
}

void configureClock(void) {
  // Configure and turn on PLL
  configurePLL();

  // Select PLL as clock source
  RCC->CFGR = RCC_CFGR_SW_PLL | (RCC->CFGR & ~RCC_CFGR_SW);
  while ((RCC->CFGR & RCC_CFGR_SWS) != RCC_CFGR_SWS_PLL)
    ;

  SystemCoreClockUpdate();
}
