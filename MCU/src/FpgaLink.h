// FpgaLink.h
// Anirudh Gupta
// anirgupta@hmc.edu
// 11/30/26
// Header file for MCU-to-FPGA packet encoding

#ifndef FPGA_LINK_H
#define FPGA_LINK_H

#include <stddef.h>
#include <stdint.h>

#define FPGA_MAP_CHUNK_MAX   128
#define FPGA_MAP_PACKET_MAX  139

// tiles points to the first byte of the chunk. offset is its location
// in the full map. Returns the packet length, or 0 for invalid input.
size_t fpgaBuildMapDataPacket(uint8_t *packet, size_t capacity,
                            uint16_t sequence, uint16_t offset,
                            const uint8_t *tiles, uint8_t count);

#endif // FPGA_LINK_H