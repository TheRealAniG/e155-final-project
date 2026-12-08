// STM32L432KC_GPIO.h
// Configure pin modes and pulls, and read or write digital pins.

#ifndef STM32L4_GPIO_H
#define STM32L4_GPIO_H

#include <stdint.h>
#include <stm32l432xx.h>
#include "STM32L432KC_RCC.h"

///////////////////////////////////////////////////////////////////////////////
// Definitions
///////////////////////////////////////////////////////////////////////////////

// Values which "val" can take on in digitalWrite()
#define PIO_LOW  0 // Value to write a pin low (0 V)
#define PIO_HIGH 1 // Value to write a pin high (3.3 V)

// Arbitrary port IDs used to easily find a pin's port
#define GPIO_PORT_A 0 // Arbitrary ID for GPIO Port A
#define GPIO_PORT_B 1 // Arbitrary ID for GPIO Port B
#define GPIO_PORT_C 2 // Arbitrary ID for GPIO Port C

// Arbitrary GPIO functions for pinMode()
#define GPIO_INPUT  0
#define GPIO_OUTPUT 1
#define GPIO_ALT    2
#define GPIO_ANALOG 3

// Values which "setting" can take on in pinResistor()
#define GPIO_PULL_UP   0 // Arbitrary ID for a pull-up resistor
#define GPIO_PULL_DOWN 1 // Arbitrary ID for a pull-down resistor
#define GPIO_FLOATING  2 // Arbitrary ID for a floating pin (neither resistor is active)

// Pin definitions for every GPIO pin
#define PA0  0
#define PA1  1
#define PA2  2
#define PA3  3
#define PA4  4
#define PA5  5
#define PA6  6
#define PA7  7
#define PA8  8
#define PA9  9
#define PA10 10
#define PA11 11
#define PA12 12
#define PA13 13
#define PA14 14
#define PA15 15
#define PB0  16
#define PB1  17
#define PB2  18
#define PB3  19
#define PB4  20
#define PB5  21
#define PB6  22
#define PB7  23
#define PB8  24
#define PB9  25
#define PB10 26
#define PB11 27
#define PB12 28
#define PB13 29
#define PB14 30
#define PB15 31
#define PC0  32
#define PC1  33
#define PC2  34
#define PC3  35
#define PC4  36
#define PC5  37
#define PC6  38
#define PC7  39
#define PC8  40
#define PC9  41
#define PC10 42
#define PC11 43
#define PC12 44
#define PC13 45
#define PC14 46
#define PC15 47

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Enable the AHB2 clock for port_id (GPIO_PORT_A, B, or C).
void gpioEnable(int port_id);

// Return the bit index (0 through 15) encoded in gpio_pin.
int gpioPinOffset(int gpio_pin);

// Return the port ID encoded in gpio_pin.
int gpioPinToPort(int gpio_pin);

// Return the register block for port, or null for an unknown port.
GPIO_TypeDef * gpioPortToBase(int port);

// Return the register block for the port encoded in gpio_pin, or null for an unknown port.
GPIO_TypeDef * gpioPinToBase(int gpio_pin);

// Apply GPIO_PULL_UP, GPIO_PULL_DOWN, or GPIO_FLOATING to pin. Enable its port first.
void pinResistor(int pin, int setting);

// Select alternate function 0 through 15 on pin after enabling its GPIO port.
void pinAlternateFunction(int pin, unsigned function);

// Set gpio_pin to the requested GPIO function after enabling its port clock.
void pinMode(int gpio_pin, int function);

// Return the sampled level of gpio_pin as zero or one.
int digitalRead(int gpio_pin);

// Set the output latch on gpio_pin to PIO_LOW or PIO_HIGH.
void digitalWrite(int gpio_pin, int val);

#endif
