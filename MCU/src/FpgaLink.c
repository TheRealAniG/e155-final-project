// FpgaLink.c
// Anirudh Gupta
// anirgupta@hmc.edu
// 11/30/26
// Source file for MCU-to-FPGA packet encoding

#include "FpgaLink.h"

#include <string.h>

#include "RaceMap.h"

#define FPGA_A6_MARKER        0xA6
#define FPGA_CMD_MAP_DATA     0x11
#define A6_HEADER_SIZE        6
#define MAP_DATA_PREFIX_SIZE  3
#define A6_CRC_SIZE           2

static void writeU16BE(uint8_t *dest, uint16_t value)
{
    dest[0] = (uint8_t)(value >> 8);
    dest[1] = (uint8_t)value;
}

static uint16_t crc16CcittFalse(const uint8_t *data, size_t length)
{
    uint16_t crc = 0xFFFF;

    for (size_t i = 0; i < length; i++) {
        crc ^= (uint16_t)data[i] << 8;

        for (unsigned int bit = 0; bit < 8; bit++) {
            if (crc & 0x8000u) {
                crc = (uint16_t)((crc << 1) ^ 0x1021u);
            } else {
                crc = (uint16_t)(crc << 1);
            }
        }
    }

    return crc;
}

size_t fpgaBuildMapDataPacket(uint8_t *packet, size_t capacity,
                             uint16_t sequence, uint16_t offset,
                             const uint8_t *tiles, uint8_t count)
{
    uint16_t payload_length = MAP_DATA_PREFIX_SIZE + count;
    size_t crc_offset = A6_HEADER_SIZE + payload_length;
    size_t packet_length = crc_offset + A6_CRC_SIZE;

    if (packet == NULL || tiles == NULL ||
        count == 0 || count > FPGA_MAP_CHUNK_MAX ||
        (uint32_t)offset + count > MAP_TILE_COUNT ||
        capacity < packet_length) {
        return 0;
    }

    // A6 header.
    packet[0] = FPGA_A6_MARKER;
    packet[1] = FPGA_CMD_MAP_DATA;
    writeU16BE(&packet[2], sequence);
    writeU16BE(&packet[4], payload_length);

    // MAP_DATA payload.
    writeU16BE(&packet[6], offset);
    packet[8] = count;
    memcpy(&packet[9], tiles, count);

    // The CRC covers the header and payload.
    writeU16BE(&packet[crc_offset], crc16CcittFalse(packet, crc_offset));

    return packet_length;
}