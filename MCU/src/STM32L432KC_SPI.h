// STM32L432KC_SPI.h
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
// cpol selects the idle clock level. cpha selects the first (0) or second (1) sampling edge.
void initSPI(int br, int cpol, int cpha);

// Initialize TIM7 before the first buffer transfer.
// Clock out length bytes from data while chip select is low.
void spiWriteBuffer(const uint8_t * data, size_t length);

// Send a command byte and receive length bytes under one CS assertion.
// Store the reply in data. Both buffer operations block until the transfer finishes.
void spiReadBuffer(uint8_t command, uint8_t * data, size_t length);

#endif
