// STM32L432KC_SPI.h
// Anirudh Gupta
// anirgupta@hmc.edu
// 12/02/26
// SPI1 configuration and raw byte transfer interface.

#ifndef STM32L4_SPI_H
#define STM32L4_SPI_H

#include <stddef.h>
#include <stdint.h>

///////////////////////////////////////////////////////////////////////////////
// Function prototypes
///////////////////////////////////////////////////////////////////////////////

// Configure SPI1 as an 8-bit master with software chip select.
// br is the SPI baud-rate field. Divisor = 2^(br + 1).
void initSPI(int br, int cpol, int cpha);

// Initialize TIM7 before the first buffer transfer.
void spiWriteBuffer(const uint8_t * data, size_t length);

// Send a command byte and receive length bytes under one CS assertion.
void spiReadBuffer(uint8_t command, uint8_t * data, size_t length);

#endif // STM32L4_SPI_H
