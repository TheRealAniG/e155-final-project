#include "main.h"
#include <math.h>
#include <stdbool.h>

#include "STM32L432KC.h"
#include "InputProcessing.h"
#include "VehiclePhysics.h"
#include "FpgaLink.h"
#include "GhostLap.h"
#include "RaceMap.h"

#define LAB_DRIVE 0
#define LAB_A6_WIRE 1
#define LAB_MAP_UPLOAD 2

#define LAB_HUD_TEST 3
#define LAB_MODE LAB_HUD_TEST

#define MENU_REFRESH_TICKS 64u
#define BUTTON_DEBOUNCE_TICKS 20u
#define FPGA_READ_STATUS 0xA7
#define STATUS_MARKER 0x5A
#define STATUS_VERSION 1
#define Q8_SCALE 256.0f

#define BRAKE_PIN PA10
#define SELECT_PIN PA4 // SW2
#define BACK_PIN PA7   // SW3
#define PHYSICS_DT 0.001f
#define POSE_INTERVAL 16 // Publish live pose every 16 physics ticks.

#if LAB_MODE < LAB_DRIVE || LAB_MODE > LAB_HUD_TEST
#error "Select a valid LAB_MODE."
#endif

#if LAB_MODE != LAB_DRIVE
static uint8_t lab_packet[FPGA_MAP_PACKET_MAX];
static volatile size_t lab_packet_length;
static volatile int lab_result;
#endif

#if LAB_MODE == LAB_MAP_UPLOAD || LAB_MODE == LAB_HUD_TEST

#define STATUS_SIZE 32u
#define STATUS_CRC_OFFSET 30u
#define STATUS_POLL_LIMIT 100u
#define MAP_SEND_ATTEMPTS 3u

static uint8_t lab_status[STATUS_SIZE];
static volatile uint8_t lab_command;
static volatile uint16_t lab_sequence;
static volatile uint16_t lab_expected_offset;
#if LAB_MODE == LAB_HUD_TEST
// -1 until sampled, -2 for an invalid reply, otherwise the FPGA error byte.
static volatile int lab_display_error = -1;
#endif

static uint16_t readBE16(const uint8_t *bytes) {
    return (uint16_t)(((uint16_t)bytes[0] << 8) | bytes[1]);
}

static bool statusCrcMatches(const uint8_t *status) {
    uint16_t crc = 0xFFFFu;

    for (size_t i = 0; i < STATUS_CRC_OFFSET; i++) {
        crc ^= (uint16_t)status[i] << 8;

        for (unsigned int bit = 0; bit < 8; bit++) {
            if (crc & 0x8000u) {
                crc = (uint16_t)((crc << 1) ^ 0x1021u);
            } else {
                crc = (uint16_t)(crc << 1);
            }
        }
    }

    return crc == readBE16(&status[STATUS_CRC_OFFSET]);
}

static bool sendAndCheck(uint8_t mapId, size_t length, uint16_t expected_offset,
                         uint8_t expected_state) {
    lab_packet_length = length;
    lab_expected_offset = expected_offset;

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
        delay_micros(TIM7, 1000);
        spiReadBuffer(FPGA_READ_STATUS, lab_status, sizeof(lab_status));

        if (lab_status[0] == STATUS_MARKER && lab_status[1] == STATUS_VERSION &&
            statusCrcMatches(lab_status) && lab_status[2] == expected_state &&
            lab_status[3] == lab_command && readBE16(&lab_status[4]) == lab_sequence &&
            readBE16(&lab_status[6]) == expected_offset && lab_status[8] == 0 &&
            lab_status[9] == mapId) {
            return true;
        }
    }

    return false;
}

static int uploadMap(const RaceMap *map) {
    // Keep BEGIN distinct from the last ACK even after an interrupted upload.
    static uint16_t nextSequence = 1;
    uint16_t offset = 0;

    size_t length = fpgaBuildMapBeginPacket(lab_packet, sizeof(lab_packet), nextSequence++, map);
    if (!sendAndCheck(map->id, length, 0, 1)) { // RECEIVING
        return -1;
    }

    while (offset < MAP_TILE_COUNT) {
        uint16_t remaining = MAP_TILE_COUNT - offset;
        uint8_t count = (remaining > FPGA_MAP_CHUNK_MAX) ? FPGA_MAP_CHUNK_MAX : (uint8_t)remaining;
        uint16_t next_offset = offset + count;

        length = fpgaBuildMapDataPacket(lab_packet, sizeof(lab_packet), nextSequence++, offset,
                                        &map->tiles[offset], count);
        if (!sendAndCheck(map->id, length, next_offset, 1)) { // RECEIVING
            return -2;
        }

        offset = next_offset;
    }

    length = fpgaBuildMapCommitPacket(lab_packet, sizeof(lab_packet), nextSequence++);
    if (!sendAndCheck(map->id, length, MAP_TILE_COUNT, 2)) { // READY
        return -3;
    }

    return 1;
}

#endif // LAB_MODE == LAB_MAP_UPLOAD

#if LAB_MODE == LAB_HUD_TEST
// A reference belongs to this map session and is replaced only by a faster lap.
static void scoreLap(FpgaRaceDisplay *hud, const uint32_t *checkpoints, uint32_t *bestCheckpoints,
                     unsigned count) {
    uint32_t time = hud->elapsedMs;
    hud->lastLapMs = time;
    if (time < hud->bestLapMs) {
        hud->bestLapMs = time;
        for (unsigned i = 0; i < count; ++i) {
            bestCheckpoints[i] = checkpoints[i];
        }
    }
}
#endif

#if LAB_MODE != LAB_A6_WIRE

static void startControls(void) {
    gpioEnable(GPIO_PORT_A);
    pinMode(BRAKE_PIN, GPIO_INPUT);
    pinResistor(BRAKE_PIN, GPIO_PULL_UP);
#if LAB_MODE == LAB_HUD_TEST
    pinMode(SELECT_PIN, GPIO_INPUT);
    pinResistor(SELECT_PIN, GPIO_PULL_UP);
    pinMode(BACK_PIN, GPIO_INPUT);
    pinResistor(BACK_PIN, GPIO_PULL_UP);
#endif
    initDMA();
    initTIM6ADC();
    startADC();
    startTIM6ADC();
    delay_micros(TIM7, 10000);
}

#if LAB_MODE == LAB_HUD_TEST
typedef struct {
    bool pressed;
    unsigned stableTicks;
} MenuButton;

// Sample every millisecond. Return true once per debounced, active-low press.
static bool pressedOnce(MenuButton *button, bool rawPressed) {
    if (rawPressed == button->pressed) {
        button->stableTicks = 0;
    } else if (++button->stableTicks == BUTTON_DEBOUNCE_TICKS) {
        button->pressed = rawPressed;
        button->stableTicks = 0;
        return rawPressed;
    }
    return false;
}

static unsigned chooseMap(unsigned selected) {
    MenuButton confirm = {.pressed = true}; // Require release on entry.
    bool stickCentered = false;
    unsigned refreshTicks = 0;
    fpgaSendMapSelection((uint8_t)(selected + 1));

    for (;;) {
        if (!tim6UpdateReady()) {
            continue;
        }
        ControlInputs inputs = processInputs(adcValues[0], adcValues[1], adcValues[2], false);
        if (fabsf(inputs.steering) < 0.2f) {
            stickCentered = true;
        } else if (stickCentered && fabsf(inputs.steering) > 0.45f) {
            selected = inputs.steering > 0.0f ? (selected + 1) % RACE_MAP_COUNT
                                              : (selected + RACE_MAP_COUNT - 1) % RACE_MAP_COUNT;
            stickCentered = false;
            refreshTicks = MENU_REFRESH_TICKS - 1; // Publish the highlight on this tick.
        }
        if (++refreshTicks == MENU_REFRESH_TICKS) {
            refreshTicks = 0;
            fpgaSendMapSelection((uint8_t)(selected + 1));
        }
        if (pressedOnce(&confirm, digitalRead(SELECT_PIN) == 0)) {
            return selected;
        }
    }
}
#endif

static void driveCar(const RaceMap *map, float spawn_x, float spawn_y, float spawn_heading) {
    CarState car;
    initVehiclePhysics(&car, spawn_x, spawn_y, spawn_heading);

    unsigned int ticksSincePose = 0;
#if LAB_MODE == LAB_HUD_TEST
    FpgaRaceDisplay hud = {.mapId = map->id,
                           .nextGate = 0,
                           .lastLapMs = UINT32_MAX,
                           .bestLapMs = UINT32_MAX,
                           .splitGate = UINT8_MAX,
                           .splitMs = UINT32_MAX};
    uint16_t displaySequence = 0;
    uint32_t checkpoints[MAP_MAX_CHECKPOINTS], bestCheckpoints[MAP_MAX_CHECKPOINTS];
    bool waitForRelease = false;
    MenuButton back = {.pressed = true};
    MenuButton retry = {.pressed = true}; // Release SW2 after confirming the map.
#endif

    for (;;) {
        if (tim6UpdateReady()) {
            bool brake_pressed = digitalRead(BRAKE_PIN) == 0;
            ControlInputs inputs =
                processInputs(adcValues[0], adcValues[1], adcValues[2], brake_pressed);

#if LAB_MODE == LAB_HUD_TEST
            if (pressedOnce(&back, digitalRead(BACK_PIN) == 0)) {
                return;
            }
            if (pressedOnce(&retry, digitalRead(SELECT_PIN) == 0)) {
                // Abandon the attempt before processing crossings or scoring this tick.
                initVehiclePhysics(&car, spawn_x, spawn_y, spawn_heading);
                hud.running = 0;
                hud.elapsedMs = 0;
                hud.completedLaps = 0;
                hud.nextGate = 0;
                hud.splitGate = UINT8_MAX;
                hud.splitMs = UINT32_MAX;
                hud.ahead = 0;
                waitForRelease = true;
                continue;
            }
            float oldX = car.x, oldY = car.y;
            if (waitForRelease && inputs.throttle <= 0.05f) {
                waitForRelease = false;
            }
            if (!waitForRelease) {
                updateMapPhysics(&car, &inputs, PHYSICS_DT, map);
            }
            if (hud.running) {
                ++hud.elapsedMs;
                ghostSample(hud.elapsedMs, &car);
            }
            const RaceGate *gate =
                hud.nextGate ? &map->checkpoints[hud.nextGate - 1] : &map->finish;
            if (crossedGate(gate, oldX, oldY, car.x, car.y)) {
                if (!hud.running) {
                    ghostStart(&car);
                    hud.running = 1;
                    hud.completedLaps = 0;
                    hud.splitGate = UINT8_MAX;
                    hud.splitMs = UINT32_MAX;
                    hud.nextGate = map->checkpoint_count ? 1 : 0;
                } else {
                    hud.splitGate = hud.nextGate;
                    hud.splitMs = UINT32_MAX;
                    if (hud.bestLapMs != UINT32_MAX) {
                        uint32_t target =
                            hud.nextGate ? bestCheckpoints[hud.nextGate - 1] : hud.bestLapMs;
                        hud.ahead = hud.elapsedMs < target;
                        hud.splitMs = hud.ahead ? target - hud.elapsedMs : hud.elapsedMs - target;
                    }
                    ++hud.eventSeq;
                    if (hud.nextGate) {
                        checkpoints[hud.nextGate - 1] = hud.elapsedMs;
                        hud.nextGate = hud.nextGate == map->checkpoint_count ? 0 : hud.nextGate + 1;
                    } else {
                        if (hud.elapsedMs < hud.bestLapMs) {
                            ghostSaveBest(hud.elapsedMs, &car);
                        }
                        scoreLap(&hud, checkpoints, bestCheckpoints, map->checkpoint_count);
                        hud.elapsedMs = 0;
                        hud.completedLaps = 1;
                        hud.running = 0;
                        waitForRelease = true;
                        initVehiclePhysics(&car, spawn_x, spawn_y, spawn_heading);
                    }
                }
            }
#else
            updateVehiclePhysics(&car, &inputs, PHYSICS_DT);
#endif
            if (++ticksSincePose >= POSE_INTERVAL) {
                ticksSincePose = 0;
#if LAB_MODE == LAB_HUD_TEST
                hud.x = (int16_t)car.x;
                hud.y = (int16_t)car.y;
                hud.cosQ8 = (int16_t)(cosf(car.heading) * Q8_SCALE);
                hud.sinQ8 = (int16_t)(sinf(car.heading) * Q8_SCALE);
                CarState ghost;
                hud.ghostVisible = hud.running && hud.bestLapMs != UINT32_MAX &&
                                   ghostReplay(hud.elapsedMs, &ghost);
                if (hud.ghostVisible) {
                    hud.ghostX = (uint16_t)ghost.x;
                    hud.ghostY = (uint16_t)ghost.y;
                    hud.ghostCos = (int16_t)(cosf(ghost.heading) * Q8_SCALE);
                    hud.ghostSin = (int16_t)(sinf(ghost.heading) * Q8_SCALE);
                }
                fpgaSendRaceDisplay(displaySequence++, &hud);
                if ((displaySequence & 63u) == 1u) {
                    spiReadBuffer(FPGA_READ_STATUS, lab_status, sizeof(lab_status));
                    lab_display_error = lab_status[0] == STATUS_MARKER &&
                                                lab_status[1] == STATUS_VERSION &&
                                                statusCrcMatches(lab_status)
                                            ? lab_status[8]
                                            : -2;
                }
#else
                fpgaSendCarState((int16_t)car.x, (int16_t)car.y,
                                 (int16_t)(cosf(car.heading) * Q8_SCALE),
                                 (int16_t)(sinf(car.heading) * Q8_SCALE));
#endif
            }
        }
    }
}

#endif

int main(void) {
    configureFlash();
    configureClock();

    initADC(); // Also initializes TIM7 for the SPI driver's CS delays.
    initSPI(4, 0, 0);

#if LAB_MODE == LAB_HUD_TEST
    startControls();
    unsigned selected = MAP_HAIRPIN;
    for (;;) {
        selected = chooseMap(selected);
        const RaceMap *map = &raceMaps[selected];
        lab_result = uploadMap(map);
        if (lab_result == 1) {
            fpgaSendMapSelection(0);
            float heading = atan2f((float)map->spawn_sin_q8, (float)map->spawn_cos_q8);
            driveCar(map, map->spawn_x, map->spawn_y, heading);
        }
    }

#elif LAB_MODE == LAB_MAP_UPLOAD
    const RaceMap *map = &raceMaps[MAP_HAIRPIN];
    lab_result = uploadMap(map);
    if (lab_result == 1) {
        startControls();
        // Start at the same pose the FPGA displays when the map becomes ready.
        float heading = atan2f((float)map->spawn_sin_q8, (float)map->spawn_cos_q8);
        driveCar(map, map->spawn_x, map->spawn_y, heading);
    }

#elif LAB_MODE == LAB_DRIVE
    startControls();
    driveCar(NULL, 96.0f, 96.0f, 0.0f);

#elif LAB_MODE == LAB_A6_WIRE
    static const uint8_t zero_tiles[FPGA_MAP_CHUNK_MAX] = {0};

    lab_packet_length = fpgaBuildMapDataPacket(lab_packet, sizeof(lab_packet), 2, 0, zero_tiles,
                                               sizeof(zero_tiles));

    if (lab_packet_length != 0) {
        spiWriteBuffer(lab_packet, lab_packet_length);
        lab_result = 1;
    } else {
        lab_result = -1;
    }
#endif

    for (;;) {
        // Pause in the debugger to inspect lab_result after a diagnostic or failure.
    }
}
