// GhostLap.c
// Record and replay the fastest lap for the current map session.

#include "GhostLap.h"

enum { SAMPLE_COUNT = 1025, INITIAL_INTERVAL_MS = 32 };

typedef struct {
  int16_t x, y, milliradians;
} Sample;

typedef struct {
  Sample samples[SAMPLE_COUNT];
  unsigned count, intervalMs, finishMs;
} Recording;

// One buffer holds the record while the other collects the current lap.
static Recording laps[2];
static unsigned bestLapIndex;

static void append(Recording * lap, const CarState * car) {
  if (lap->count == SAMPLE_COUNT) {
    // Keep the start and every other sample when a long lap fills RAM.
    for (unsigned i = 1; i <= SAMPLE_COUNT / 2; ++i) {
      lap->samples[i] = lap->samples[2 * i];
    }
    lap->count = SAMPLE_COUNT / 2 + 1;
    lap->intervalMs *= 2;
  }
  lap->samples[lap->count++] =
      (Sample){(int16_t)car->x, (int16_t)car->y, (int16_t)(1000.0f * car->heading)};
}

void ghostStart(const CarState * car) {
  Recording * lap = &laps[bestLapIndex ^ 1u];
  lap->count = 0;
  lap->intervalMs = INITIAL_INTERVAL_MS;
  append(lap, car);
}

void ghostSample(unsigned elapsedMs, const CarState * car) {
  Recording * lap = &laps[bestLapIndex ^ 1u];
  // After compaction the next regular sample must align to the new grid.
  unsigned interval = lap->count == SAMPLE_COUNT ? 2 * lap->intervalMs : lap->intervalMs;
  if (elapsedMs && (elapsedMs & (interval - 1)) == 0) {
    append(lap, car);
  }
}

void ghostSaveBest(unsigned elapsedMs, const CarState * car) {
  Recording * lap = &laps[bestLapIndex ^ 1u];
  if ((lap->count - 1) * lap->intervalMs < elapsedMs) {
    append(lap, car);
  }
  lap->finishMs = elapsedMs;
  bestLapIndex ^= 1u;
}

bool ghostReplay(unsigned elapsedMs, CarState * pose) {
  const Recording * lap = &laps[bestLapIndex];
  if (lap->count < 2 || elapsedMs > lap->finishMs) {
    return false;
  }
  unsigned i = elapsedMs / lap->intervalMs;
  if (i >= lap->count - 1) {
    i = lap->count - 2;
  }
  unsigned start = i * lap->intervalMs;
  unsigned end = i + 2 == lap->count ? lap->finishMs : start + lap->intervalMs;
  float fraction = (float)(elapsedMs - start) / (end - start);
  Sample a = lap->samples[i], b = lap->samples[i + 1];
  // Interpolate across the shorter arc when the heading wraps at +/- pi.
  int turn = b.milliradians - a.milliradians;
  if (turn > 3142) {
    turn -= 6283;
  }
  if (turn < -3142) {
    turn += 6283;
  }
  pose->x = a.x + fraction * (b.x - a.x);
  pose->y = a.y + fraction * (b.y - a.y);
  pose->heading = (a.milliradians + fraction * turn) * 0.001f;
  return true;
}
