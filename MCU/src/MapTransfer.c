// MapTransfer.c
// Upload map chunks and check FPGA acknowledgments over SPI.

#include "MapTransfer.h"
#include "STM32L432KC.h"
#include "FpgaLink.h"

#define FPGA_READ_STATUS 0xA7
#define STATUS_MARKER    0x5A
#define STATUS_VERSION   1
#if LAB_MODE != LAB_DRIVE
static uint8_t lab_packet[FPGA_MAP_PACKET_MAX];
static volatile size_t lab_packet_length;
static volatile int lab_result;
#endif

#if LAB_MODE == LAB_MAP_UPLOAD || LAB_MODE == LAB_HUD_TEST

#define STATUS_SIZE       32u
#define STATUS_CRC_OFFSET 30u
#define STATUS_POLL_LIMIT 100u
#define MAP_SEND_ATTEMPTS 3u

// Byte positions in the FPGA status reply.
enum {
  STATUS_MAGIC,
  STATUS_REVISION,
  STATUS_STATE,
  STATUS_COMMAND,
  STATUS_SEQUENCE,
  STATUS_OFFSET = 6,
  STATUS_ERROR = 8,
  STATUS_MAP_ID
};
enum { MAP_RECEIVING = 1, MAP_READY = 2 };
#define STATUS_POLL_DELAY_US 1000

static uint8_t lab_status[STATUS_SIZE];
static volatile uint8_t lab_command;
static volatile uint16_t lab_sequence;
static volatile uint16_t lab_expected_offset;
#if LAB_MODE == LAB_HUD_TEST
// -1 until sampled, -2 for an invalid reply, otherwise the FPGA error byte.
static volatile int lab_display_error = -1;
#endif

static uint16_t readBE16(const uint8_t * bytes) {
  return (uint16_t)(((uint16_t)bytes[0] << 8) | bytes[1]);
}

static bool statusCrcMatches(const uint8_t * status) {
  return fpgaCrc16(status, STATUS_CRC_OFFSET) == readBE16(status + STATUS_CRC_OFFSET);
}

static bool sendAndCheck(uint8_t mapId, size_t length, uint16_t expectedOffset,
                         uint8_t expectedState) {
  lab_packet_length = length;
  lab_expected_offset = expectedOffset;

  if (length == 0) {
    return false;
  }

  lab_command = lab_packet[1];
  lab_sequence = readBE16(&lab_packet[2]);
  for (unsigned int poll = 0; poll < MAP_SEND_ATTEMPTS * STATUS_POLL_LIMIT; poll++) {
    // Retry the exact packet and sequence if its ACK window expires.
    if (poll % STATUS_POLL_LIMIT == 0) {
      spiWriteBuffer(lab_packet, length);
    }
    // Give the FPGA time to process the map command.
    delay_micros(TIM7, STATUS_POLL_DELAY_US);
    spiReadBuffer(FPGA_READ_STATUS, lab_status, sizeof(lab_status));

    if (lab_status[STATUS_MAGIC] == STATUS_MARKER &&
        lab_status[STATUS_REVISION] == STATUS_VERSION && statusCrcMatches(lab_status) &&
        lab_status[STATUS_STATE] == expectedState && lab_status[STATUS_COMMAND] == lab_command &&
        readBE16(&lab_status[STATUS_SEQUENCE]) == lab_sequence &&
        readBE16(&lab_status[STATUS_OFFSET]) == expectedOffset && lab_status[STATUS_ERROR] == 0 &&
        lab_status[STATUS_MAP_ID] == mapId) {
      return true;
    }
  }

  return false;
}

static int sendMap(const RaceMap * map) {
  // Keep BEGIN distinct from the last ACK even after an interrupted upload.
  static uint16_t nextSequence = 1;
  uint16_t offset = 0;

  size_t length = fpgaBuildMapBeginPacket(lab_packet, sizeof(lab_packet), nextSequence++, map);
  if (!sendAndCheck(map->id, length, 0, MAP_RECEIVING)) {
    return -1;
  }

  while (offset < MAP_TILE_COUNT) {
    uint16_t remaining = MAP_TILE_COUNT - offset;
    uint8_t count = (remaining > FPGA_MAP_CHUNK_MAX) ? FPGA_MAP_CHUNK_MAX : (uint8_t)remaining;
    uint16_t nextOffset = offset + count;

    length = fpgaBuildMapDataPacket(lab_packet, sizeof(lab_packet), nextSequence++, offset,
                                    &map->tiles[offset], count);
    if (!sendAndCheck(map->id, length, nextOffset, MAP_RECEIVING)) {
      return -2;
    }

    offset = nextOffset;
  }

  length = fpgaBuildMapCommitPacket(lab_packet, sizeof(lab_packet), nextSequence++);
  if (!sendAndCheck(map->id, length, MAP_TILE_COUNT, MAP_READY)) {
    return -3;
  }

  return 1;
}

bool uploadMap(const RaceMap * map) {
  if (map == NULL) {
    return false;
  }
  lab_result = sendMap(map);
  return lab_result == 1;
}

#if LAB_MODE == LAB_HUD_TEST
void pollDisplayStatus(void) {
  spiReadBuffer(FPGA_READ_STATUS, lab_status, sizeof(lab_status));
  lab_display_error = lab_status[STATUS_MAGIC] == STATUS_MARKER &&
                              lab_status[STATUS_REVISION] == STATUS_VERSION &&
                              statusCrcMatches(lab_status)
                          ? lab_status[STATUS_ERROR]
                          : -2;
}
#endif
#endif // Map upload and HUD modes

#if LAB_MODE == LAB_A6_WIRE
void runWireTest(void) {
  static const uint8_t zero_tiles[FPGA_MAP_CHUNK_MAX] = {0};

  lab_packet_length =
      fpgaBuildMapDataPacket(lab_packet, sizeof(lab_packet), 2, 0, zero_tiles, sizeof(zero_tiles));

  if (lab_packet_length != 0) {
    spiWriteBuffer(lab_packet, lab_packet_length);
    lab_result = 1;
  } else {
    lab_result = -1;
  }
}
#endif
