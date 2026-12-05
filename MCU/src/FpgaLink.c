// FpgaLink.c
// Anirudh Gupta
// anirgupta@hmc.edu
// 12/02/26
// Encode MCU-to-FPGA car pose and map packets.

#include "FpgaLink.h"

#include <string.h>

#include "STM32L432KC_SPI.h"

#define FPGA_A5_MARKER        0xA5
#define A5_PACKET_SIZE        10u

#define FPGA_A6_MARKER        0xA6
#define FPGA_CMD_MAP_BEGIN    0x10
#define FPGA_CMD_MAP_DATA     0x11
#define FPGA_CMD_MAP_COMMIT   0x12

#define A6_HEADER_SIZE         6u
#define A6_CRC_SIZE            2u
#define MAP_DATA_PREFIX_SIZE   3u
#define MAP_BEGIN_FIXED_SIZE  26u
#define MAP_GATE_SIZE          8u
#define MAP_WIRE_REVISION      1u

static void writeU16BE(uint8_t *dest, uint16_t value)
{
    dest[0] = (uint8_t)(value >> 8);
    dest[1] = (uint8_t)value;
}

static void writeU32BE(uint8_t *dest, uint32_t value)
{
    writeU16BE(dest, (uint16_t)(value >> 16));
    writeU16BE(dest + 2, (uint16_t)value);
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

static void writeA6Header(uint8_t *packet, uint8_t command,
                          uint16_t sequence, uint16_t payload_length)
{
    packet[0] = FPGA_A6_MARKER;
    packet[1] = command;
    writeU16BE(&packet[2], sequence);
    writeU16BE(&packet[4], payload_length);
}

static void writeRaceGate(uint8_t *dest, const RaceGate *gate)
{
    dest[0] = gate->axis;
    dest[1] = (uint8_t)gate->direction;
    writeU16BE(&dest[2], gate->position);
    writeU16BE(&dest[4], gate->span_start);
    writeU16BE(&dest[6], gate->span_end);
}

void fpgaSendCarState(int16_t x, int16_t y,
                      int16_t cosQ8, int16_t sinQ8)
{
    uint8_t packet[A5_PACKET_SIZE];

    packet[0] = FPGA_A5_MARKER;
    writeU16BE(&packet[1], (uint16_t)x);
    writeU16BE(&packet[3], (uint16_t)y);
    writeU16BE(&packet[5], (uint16_t)cosQ8);
    writeU16BE(&packet[7], (uint16_t)sinQ8);

    uint8_t checksum = 0;
    for (size_t i = 0; i < sizeof(packet) - 1; i++) {
        checksum ^= packet[i];
    }
    packet[sizeof(packet) - 1] = checksum;

    spiWriteBuffer(packet, sizeof(packet));
}

void fpgaSendMapSelection(uint8_t slot)
{
    enum { CRC_OFFSET = A6_HEADER_SIZE + 1 };
    uint8_t packet[CRC_OFFSET + A6_CRC_SIZE];
    writeA6Header(packet, 0x21, 0, 1);
    packet[A6_HEADER_SIZE] = slot;
    writeU16BE(packet + CRC_OFFSET, crc16CcittFalse(packet, CRC_OFFSET));
    spiWriteBuffer(packet, sizeof(packet));
}

void fpgaSendRaceDisplay(uint16_t sequence, const FpgaRaceDisplay *state)
{
    enum { DISPLAY_SIZE = 48, CRC_OFFSET = A6_HEADER_SIZE + DISPLAY_SIZE };
    uint8_t packet[CRC_OFFSET + A6_CRC_SIZE] = {0};
    uint8_t *payload = packet + A6_HEADER_SIZE;

    writeA6Header(packet, 0x20, sequence, DISPLAY_SIZE);
    payload[0] = 2; // RACING
    payload[1] = state->mapId;
    payload[2] = state->running;
    payload[3] = state->nextGate;
    writeU16BE(payload + 4, (uint16_t)state->x);
    writeU16BE(payload + 6, (uint16_t)state->y);
    writeU16BE(payload + 8, (uint16_t)state->cosQ8);
    writeU16BE(payload + 10, (uint16_t)state->sinQ8);
    writeU32BE(payload + 12, state->elapsedMs);
    writeU16BE(payload + 16, state->completedLaps);
    writeU32BE(payload + 18, state->lastLapMs);
    writeU32BE(payload + 22, state->bestLapMs);
    payload[26] = state->splitGate;
    writeU32BE(payload + 27, state->splitMs);
    writeU16BE(payload + 31, state->eventSeq);
    // Former leaderboard count and first slot. Heading follows the coordinates; bytes 42..45 stay reserved.
    payload[33] = state->ghostVisible;
    writeU16BE(payload + 34, state->ghostX);
    writeU16BE(payload + 36, state->ghostY);
    writeU16BE(payload + 38, (uint16_t)state->ghostCos);
    writeU16BE(payload + 40, (uint16_t)state->ghostSin);
    payload[46] = state->ahead; // Sign of the magnitude at offset 27.
    writeU16BE(packet + CRC_OFFSET, crc16CcittFalse(packet, CRC_OFFSET));
    spiWriteBuffer(packet, sizeof(packet));
}

size_t fpgaBuildMapBeginPacket(uint8_t *packet, size_t capacity,
                               uint16_t sequence, const RaceMap *map)
{
    if (packet == NULL || map == NULL ||
        map->checkpoint_count > MAP_MAX_CHECKPOINTS) {
        return 0;
    }

    uint16_t payload_length = MAP_BEGIN_FIXED_SIZE +
                              MAP_GATE_SIZE * map->checkpoint_count;
    size_t crc_offset = A6_HEADER_SIZE + payload_length;
    size_t packet_length = crc_offset + A6_CRC_SIZE;

    if (capacity < packet_length) {
        return 0;
    }

    writeA6Header(packet, FPGA_CMD_MAP_BEGIN, sequence, payload_length);

    uint8_t *payload = &packet[A6_HEADER_SIZE];
    payload[0] = map->id;
    payload[1] = MAP_WIRE_REVISION;
    payload[2] = MAP_WIDTH_TILES;
    payload[3] = MAP_HEIGHT_TILES;
    payload[4] = MAP_TILE_SIZE_PX;
    payload[5] = map->checkpoint_count;

    writeU16BE(&payload[6],  (uint16_t)map->spawn_x);
    writeU16BE(&payload[8],  (uint16_t)map->spawn_y);
    writeU16BE(&payload[10], (uint16_t)map->spawn_cos_q8);
    writeU16BE(&payload[12], (uint16_t)map->spawn_sin_q8);
    writeU16BE(&payload[14], MAP_TILE_COUNT);
    writeU16BE(&payload[16], crc16CcittFalse(map->tiles, MAP_TILE_COUNT));

    writeRaceGate(&payload[18], &map->finish);

    for (size_t i = 0; i < map->checkpoint_count; i++) {
        size_t gate_offset = MAP_BEGIN_FIXED_SIZE + i * MAP_GATE_SIZE;
        writeRaceGate(&payload[gate_offset], &map->checkpoints[i]);
    }

    writeU16BE(&packet[crc_offset], crc16CcittFalse(packet, crc_offset));

    return packet_length;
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

    writeA6Header(packet, FPGA_CMD_MAP_DATA, sequence, payload_length);

    uint8_t *payload = &packet[A6_HEADER_SIZE];
    writeU16BE(&payload[0], offset);
    payload[2] = count;
    memcpy(&payload[MAP_DATA_PREFIX_SIZE], tiles, count);

    writeU16BE(&packet[crc_offset], crc16CcittFalse(packet, crc_offset));

    return packet_length;
}

size_t fpgaBuildMapCommitPacket(uint8_t *packet, size_t capacity,
                                uint16_t sequence)
{
    size_t packet_length = A6_HEADER_SIZE + A6_CRC_SIZE;

    if (packet == NULL || capacity < packet_length) {
        return 0;
    }

    writeA6Header(packet, FPGA_CMD_MAP_COMMIT, sequence, 0);
    writeU16BE(&packet[A6_HEADER_SIZE],
               crc16CcittFalse(packet, A6_HEADER_SIZE));

    return packet_length;
}
