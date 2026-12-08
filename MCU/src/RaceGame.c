// RaceGame.c
// Menu input, race updates, and display scheduling.

#include "RaceGame.h"
#include "MapTransfer.h"
#include <math.h>
#include <stdbool.h>

#include "STM32L432KC.h"
#include "InputProcessing.h"
#include "VehiclePhysics.h"
#include "FpgaLink.h"
#include "GhostLap.h"
#include "RaceMap.h"

#define MENU_REFRESH_TICKS         64u
#define BUTTON_DEBOUNCE_TICKS      20u
#define MENU_CENTER_THRESHOLD      0.2f
#define MENU_MOVE_THRESHOLD        0.45f
#define THROTTLE_RELEASE_THRESHOLD 0.05f
#define DISPLAY_STATUS_INTERVAL    64u
#define CONTROLS_SETTLE_US         10000u
#define Q8_SCALE                   256.0f

#define BRAKE_PIN     PA10
#define SELECT_PIN    PA4 // SW2
#define BACK_PIN      PA7 // SW3
#define PHYSICS_DT    0.001f
#define POSE_INTERVAL 16 // Publish live pose every 16 physics ticks.

#if LAB_MODE == LAB_HUD_TEST
// A reference belongs to this map session and is replaced only by a faster lap.
static void scoreLap(FpgaRaceDisplay * hud, const uint32_t * checkpoints,
                     uint32_t * bestCheckpoints, unsigned count) {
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
  // Arm DMA and ADC before TIM6 starts issuing scan triggers.
  initDMA();
  initTIM6ADC();
  startADC();
  startTIM6ADC();
  delay_micros(TIM7, CONTROLS_SETTLE_US);
}

#if LAB_MODE == LAB_HUD_TEST
typedef struct {
  bool pressed;
  unsigned stableTicks;
} MenuButton;

// Sample every millisecond. Return true once per debounced, active-low press.
static bool pressedOnce(MenuButton * button, bool rawPressed) {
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
    if (fabsf(inputs.steering) < MENU_CENTER_THRESHOLD) {
      stickCentered = true;
    } else if (stickCentered && fabsf(inputs.steering) > MENU_MOVE_THRESHOLD) {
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

static void publishDisplay(FpgaRaceDisplay * hud, const CarState * car, uint16_t * sequence) {
  hud->x = (int16_t)car->x;
  hud->y = (int16_t)car->y;
  hud->cosQ8 = (int16_t)(cosf(car->heading) * Q8_SCALE);
  hud->sinQ8 = (int16_t)(sinf(car->heading) * Q8_SCALE);
  CarState ghost;
  hud->ghostVisible =
      hud->running && hud->bestLapMs != UINT32_MAX && ghostReplay(hud->elapsedMs, &ghost);
  if (hud->ghostVisible) {
    hud->ghostX = (uint16_t)ghost.x;
    hud->ghostY = (uint16_t)ghost.y;
    hud->ghostCos = (int16_t)(cosf(ghost.heading) * Q8_SCALE);
    hud->ghostSin = (int16_t)(sinf(ghost.heading) * Q8_SCALE);
  }
  fpgaSendRaceDisplay((*sequence)++, hud);
  if ((*sequence & (DISPLAY_STATUS_INTERVAL - 1u)) == 1u) {
    pollDisplayStatus();
  }
}

typedef struct {
  FpgaRaceDisplay hud;
  uint32_t checkpoints[MAP_MAX_CHECKPOINTS];
  uint32_t bestCheckpoints[MAP_MAX_CHECKPOINTS];
  bool waitForRelease;
} RaceSession;

static void crossRaceGate(RaceSession * race, CarState * car, const RaceMap * map,
                          float spawnHeading) {
  if (!race->hud.running) {
    ghostStart(car);
    race->hud.running = 1;
    race->hud.completedLaps = 0;
    race->hud.splitGate = UINT8_MAX;
    race->hud.splitMs = UINT32_MAX;
    race->hud.nextGate = map->checkpoint_count ? 1 : 0;
  } else {
    race->hud.splitGate = race->hud.nextGate;
    race->hud.splitMs = UINT32_MAX;
    if (race->hud.bestLapMs != UINT32_MAX) {
      uint32_t target =
          race->hud.nextGate ? race->bestCheckpoints[race->hud.nextGate - 1] : race->hud.bestLapMs;
      race->hud.ahead = race->hud.elapsedMs < target;
      race->hud.splitMs =
          race->hud.ahead ? target - race->hud.elapsedMs : race->hud.elapsedMs - target;
    }
    ++race->hud.eventSeq;
    if (race->hud.nextGate) {
      race->checkpoints[race->hud.nextGate - 1] = race->hud.elapsedMs;
      race->hud.nextGate = race->hud.nextGate == map->checkpoint_count ? 0 : race->hud.nextGate + 1;
    } else {
      if (race->hud.elapsedMs < race->hud.bestLapMs) {
        ghostSaveBest(race->hud.elapsedMs, car);
      }
      scoreLap(&race->hud, race->checkpoints, race->bestCheckpoints, map->checkpoint_count);
      race->hud.elapsedMs = 0;
      race->hud.completedLaps = 1;
      race->hud.running = 0;
      race->waitForRelease = true;
      initVehiclePhysics(car, map->spawn_x, map->spawn_y, spawnHeading);
    }
  }
}

static void restartAttempt(RaceSession * race, CarState * car, const RaceMap * map,
                           float spawnHeading) {
  // Abandon the attempt before processing crossings or scoring this tick.
  initVehiclePhysics(car, map->spawn_x, map->spawn_y, spawnHeading);
  race->hud.running = 0;
  race->hud.elapsedMs = 0;
  race->hud.completedLaps = 0;
  race->hud.nextGate = 0;
  race->hud.splitGate = UINT8_MAX;
  race->hud.splitMs = UINT32_MAX;
  race->hud.ahead = 0;
  race->waitForRelease = true;
}

static void advanceRace(RaceSession * race, CarState * car, const ControlInputs * inputs,
                        const RaceMap * map, float spawnHeading) {
  float oldX = car->x, oldY = car->y;
  if (race->waitForRelease && inputs->throttle <= THROTTLE_RELEASE_THRESHOLD) {
    race->waitForRelease = false;
  }
  if (!race->waitForRelease) {
    updateMapPhysics(car, inputs, PHYSICS_DT, map);
  }
  if (race->hud.running) {
    ++race->hud.elapsedMs;
    ghostSample(race->hud.elapsedMs, car);
  }
  // Gate zero is the finish line. Checkpoints are numbered starting at one.
  const RaceGate * gate =
      race->hud.nextGate ? &map->checkpoints[race->hud.nextGate - 1] : &map->finish;
  if (crossedGate(gate, oldX, oldY, car->x, car->y)) {
    crossRaceGate(race, car, map, spawnHeading);
  }
}
#endif

static void driveCar(const RaceMap * map, float spawnX, float spawnY, float spawnHeading) {
  CarState car;
  initVehiclePhysics(&car, spawnX, spawnY, spawnHeading);

  unsigned int ticksSincePose = 0;
#if LAB_MODE == LAB_HUD_TEST
  RaceSession race = {.hud = {.mapId = map->id,
                              .nextGate = 0,
                              .lastLapMs = UINT32_MAX,
                              .bestLapMs = UINT32_MAX,
                              .splitGate = UINT8_MAX,
                              .splitMs = UINT32_MAX}};
  uint16_t displaySequence = 0;
  MenuButton back = {.pressed = true};
  MenuButton retry = {.pressed = true}; // Release SW2 after confirming the map.
#endif

  for (;;) {
    if (tim6UpdateReady()) {
      bool brakePressed = digitalRead(BRAKE_PIN) == 0;
      ControlInputs inputs = processInputs(adcValues[0], adcValues[1], adcValues[2], brakePressed);

#if LAB_MODE == LAB_HUD_TEST
      if (pressedOnce(&back, digitalRead(BACK_PIN) == 0)) {
        return;
      }
      if (pressedOnce(&retry, digitalRead(SELECT_PIN) == 0)) {
        restartAttempt(&race, &car, map, spawnHeading);
        continue;
      }
      advanceRace(&race, &car, &inputs, map, spawnHeading);
#else
      updateVehiclePhysics(&car, &inputs, PHYSICS_DT);
#endif
      if (++ticksSincePose >= POSE_INTERVAL) {
        ticksSincePose = 0;
#if LAB_MODE == LAB_HUD_TEST
        publishDisplay(&race.hud, &car, &displaySequence);
#else
        fpgaSendCarState((int16_t)car.x, (int16_t)car.y, (int16_t)(cosf(car.heading) * Q8_SCALE),
                         (int16_t)(sinf(car.heading) * Q8_SCALE));
#endif
      }
    }
  }
}

#endif

#if LAB_MODE == LAB_HUD_TEST || LAB_MODE == LAB_MAP_UPLOAD
static void driveFromSpawn(const RaceMap * map) {
  float heading = atan2f((float)map->spawn_sin_q8, (float)map->spawn_cos_q8);
  driveCar(map, map->spawn_x, map->spawn_y, heading);
}
#endif

void runGame(void) {
#if LAB_MODE == LAB_HUD_TEST
  startControls();
  unsigned selected = MAP_HAIRPIN;
  for (;;) {
    selected = chooseMap(selected);
    const RaceMap * map = &raceMaps[selected];
    if (uploadMap(map)) {
      fpgaSendMapSelection(0);
      driveFromSpawn(map);
    }
  }

#elif LAB_MODE == LAB_MAP_UPLOAD
  const RaceMap * map = &raceMaps[MAP_HAIRPIN];
  if (uploadMap(map)) {
    startControls();
    // Start at the same pose the FPGA displays when the map becomes ready.
    driveFromSpawn(map);
  }

#elif LAB_MODE == LAB_DRIVE
  startControls();
  driveCar(NULL, 96.0f, 96.0f, 0.0f);

#elif LAB_MODE == LAB_A6_WIRE
  runWireTest();
#endif

  for (;;) {
    // Pause in the debugger to inspect lab_result after a diagnostic or failure.
  }
}
