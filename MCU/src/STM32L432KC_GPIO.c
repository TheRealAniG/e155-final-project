// STM32L432KC_GPIO.c
// Configure pin modes and pulls, and read or write digital pins.
// Enable the port clock before configuring pins or accessing their levels.

#include "STM32L432KC_GPIO.h"
#include <stddef.h>

///////////////////////////////////////////////////////////////////////////////
// GPIO helper functions
///////////////////////////////////////////////////////////////////////////////

void gpioEnable(int port_id) {
  switch (port_id) {
    case GPIO_PORT_A:
      RCC->AHB2ENR |= RCC_AHB2ENR_GPIOAEN;
      break;
    case GPIO_PORT_B:
      RCC->AHB2ENR |= RCC_AHB2ENR_GPIOBEN;
      break;
    case GPIO_PORT_C:
      RCC->AHB2ENR |= RCC_AHB2ENR_GPIOCEN;
      break;
  }
}

/* Decode the pin number within its port.
 *    -- gpio_pin: encoded pin ID, e.g. PB3
 *    -- return: bit position in the port (0 through 15) */
int gpioPinOffset(int gpio_pin) {
  return gpio_pin & 0x0F;
}

int gpioPinToPort(int gpio_pin) {
  // Shift to the right by 4 bits since there are 16 (2^4) pins per port
  return gpio_pin >> 4;
}

GPIO_TypeDef * gpioPortToBase(int port) {
  GPIO_TypeDef * registers = 0;
  switch (port) {
    case GPIO_PORT_A:
      registers = (GPIO_TypeDef *)GPIOA_BASE;
      break;
    case GPIO_PORT_B:
      registers = (GPIO_TypeDef *)GPIOB_BASE;
      break;
    case GPIO_PORT_C:
      registers = (GPIO_TypeDef *)GPIOC_BASE;
      break;
  }
  return registers;
}

GPIO_TypeDef * gpioPinToBase(int gpio_pin) {
  return gpioPortToBase(gpioPinToPort(gpio_pin));
}

///////////////////////////////////////////////////////////////////////////////
// Pin configuration and digital I/O
///////////////////////////////////////////////////////////////////////////////

void pinAlternateFunction(int pin, unsigned function) {
  GPIO_TypeDef * port = gpioPinToBase(pin);
  if (port == NULL || function > 15u) {
    return;
  }
  // Each AFR holds eight four-bit function selectors.
  unsigned offset = (unsigned)gpioPinOffset(pin);
  unsigned shift = (offset % 8u) * 4u;
  pinMode(pin, GPIO_ALT);
  port->AFR[offset / 8u] &= ~(0xFu << shift);
  port->AFR[offset / 8u] |= function << shift;
}

void pinMode(int gpio_pin, int function) {
  GPIO_TypeDef * port = gpioPinToBase(gpio_pin);
  if (port == NULL) {
    return;
  }
  int pin_offset = gpioPinOffset(gpio_pin);

  switch (function) {
    case GPIO_INPUT:
      port->MODER &= ~(0b11u << 2 * pin_offset);
      break;
    case GPIO_OUTPUT:
      port->MODER |= (0b1u << 2 * pin_offset);
      port->MODER &= ~(0b1u << (2 * pin_offset + 1));
      break;
    case GPIO_ALT:
      port->MODER &= ~(0b1u << 2 * pin_offset);
      port->MODER |= (0b1u << (2 * pin_offset + 1));
      break;
    case GPIO_ANALOG:
      port->MODER |= (0b11u << 2 * pin_offset);
      break;
  }
}

int digitalRead(int gpio_pin) {
  GPIO_TypeDef * port = gpioPinToBase(gpio_pin);
  if (port == NULL) {
    return 0;
  }
  int pin_offset = gpioPinOffset(gpio_pin);

  return ((port->IDR) >> pin_offset) & 1;
}

void digitalWrite(int gpio_pin, int val) {
  GPIO_TypeDef * port = gpioPinToBase(gpio_pin);
  if (port == NULL) {
    return;
  }
  int pin_offset = gpioPinOffset(gpio_pin);

  if (val == 1) {
    port->ODR |= (1u << pin_offset);
  } else if (val == 0) {
    port->ODR &= ~(1u << pin_offset);
  }
}

void pinResistor(int pin, int setting) {
  GPIO_TypeDef * port = gpioPinToBase(pin);
  if (port == NULL) {
    return;
  }
  int pin_offset = gpioPinOffset(pin);

  // Clear the existing pull-up/pull-down configuration
  port->PUPDR &= ~(0b11u << (2 * pin_offset));

  if (setting == GPIO_PULL_UP) {
    port->PUPDR |= (0b01u << (2 * pin_offset));
  } else if (setting == GPIO_PULL_DOWN) {
    port->PUPDR |= (0b10u << (2 * pin_offset));
  }
}
