// STM32L432KC_FLASH.c
// Set flash latency and prefetch before switching to the 80 MHz system clock.

#include "STM32L432KC_FLASH.h"

void configureFlash(void) {
  FLASH->ACR |= FLASH_ACR_LATENCY_4WS;
  FLASH->ACR |= FLASH_ACR_PRFTEN;
}
