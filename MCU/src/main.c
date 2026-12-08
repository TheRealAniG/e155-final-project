// main.c
// Initialize the board and enter the selected game mode.

#include "main.h"
#include "STM32L432KC.h"
#include "RaceGame.h"

#define SPI_DIVIDE_BY_32 4
#define SPI_IDLE_LOW     0
#define SPI_FIRST_EDGE   0

int main(void) {
  configureFlash();
  configureClock();
  initADC();
  initSPI(SPI_DIVIDE_BY_32, SPI_IDLE_LOW, SPI_FIRST_EDGE);
  runGame();
  return 0;
}
