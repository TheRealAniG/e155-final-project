// STM32L432KC_SPI.c
// Anirudh Gupta
// anirgupta@hmc.edu
// 12/02/26
// SPI1 initialization, chip select timing, and raw byte transfers.

#include "STM32L432KC_SPI.h"

#include "STM32L432KC_GPIO.h"
#include "STM32L432KC_TIM.h"

#define SPI_SCK_PIN   PB3
#define SPI_MOSI_PIN  PB5
#define SPI_MISO_PIN  PA6
#define SPI_CE_PIN    PA9

#define SPI_AF          5u
#define SPI_CS_DELAY_US 3u

void initSPI(int br, int cpol, int cpha)
{
    DBGMCU->CR &= ~DBGMCU_CR_TRACE_IOEN;  // Release PB3 from SWO

    gpioEnable(GPIO_PORT_A);
    gpioEnable(GPIO_PORT_B);

    // SCK on PB3, AF5.
    pinMode(SPI_SCK_PIN, GPIO_ALT);
    GPIOB->AFR[0] &= ~GPIO_AFRL_AFSEL3_Msk;
    GPIOB->AFR[0] |= SPI_AF << GPIO_AFRL_AFSEL3_Pos;

    // MOSI on PB5, AF5.
    pinMode(SPI_MOSI_PIN, GPIO_ALT);
    GPIOB->AFR[0] &= ~GPIO_AFRL_AFSEL5_Msk;
    GPIOB->AFR[0] |= SPI_AF << GPIO_AFRL_AFSEL5_Pos;

    // MISO on PA6, AF5.
    pinMode(SPI_MISO_PIN, GPIO_ALT);
    GPIOA->AFR[0] &= ~GPIO_AFRL_AFSEL6_Msk;
    GPIOA->AFR[0] |= SPI_AF << GPIO_AFRL_AFSEL6_Pos;

    // Set active-low chip select idle before switching PA9 to output.
    digitalWrite(SPI_CE_PIN, PIO_HIGH);
    pinMode(SPI_CE_PIN, GPIO_OUTPUT);

    RCC->APB2ENR |= RCC_APB2ENR_SPI1EN;

    // Disable SPI before changing its configuration.
    SPI1->CR1 &= ~SPI_CR1_SPE;

    SPI1->CR1 &= ~SPI_CR1_BR;
    SPI1->CR1 |= (uint32_t)br << SPI_CR1_BR_Pos;

    SPI1->CR1 &= ~SPI_CR1_CPOL;
    SPI1->CR1 |= (uint32_t)cpol << SPI_CR1_CPOL_Pos;

    SPI1->CR1 &= ~SPI_CR1_CPHA;
    SPI1->CR1 |= (uint32_t)cpha << SPI_CR1_CPHA_Pos;

    // Use 8-bit frames and an 8-bit RX FIFO threshold.
    SPI1->CR2 &= ~SPI_CR2_DS;
    SPI1->CR2 |= 0x7u << SPI_CR2_DS_Pos;
    SPI1->CR2 |= SPI_CR2_FRXTH;

    // MSB first, software-managed NSS, master mode.
    SPI1->CR1 &= ~SPI_CR1_LSBFIRST;
    SPI1->CR1 |= SPI_CR1_SSM | SPI_CR1_SSI | SPI_CR1_MSTR;

    SPI1->CR1 |= SPI_CR1_SPE;
}

static uint8_t spiTransferByte(uint8_t data)
{
    while (!(SPI1->SR & SPI_SR_TXE)) {
    }

    *(volatile uint8_t *)&SPI1->DR = data;

    while (!(SPI1->SR & SPI_SR_RXNE)) {
    }

    return *(volatile uint8_t *)&SPI1->DR;
}

static void spiBeginTransaction(void)
{
    digitalWrite(SPI_CE_PIN, PIO_LOW);
    delay_micros(TIM7, SPI_CS_DELAY_US);
}

static void spiEndTransaction(void)
{
    // Let the final byte finish on the wire before releasing CS.
    while (SPI1->SR & SPI_SR_BSY) {
    }

    digitalWrite(SPI_CE_PIN, PIO_HIGH);
    delay_micros(TIM7, SPI_CS_DELAY_US);
}

void spiWriteBuffer(const uint8_t *data, size_t length)
{
    if (data == NULL || length == 0) {
        return;
    }

    spiBeginTransaction();

    for (size_t i = 0; i < length; i++) {
        (void)spiTransferByte(data[i]);
    }

    spiEndTransaction();
}

void spiReadBuffer(uint8_t command, uint8_t *data, size_t length)
{
    if (data == NULL || length == 0) {
        return;
    }

    spiBeginTransaction();
    (void)spiTransferByte(command);

    // Transmit dummy bytes to clock the reply in over MISO.
    for (size_t i = 0; i < length; i++) {
        data[i] = spiTransferByte(0x00);
    }

    spiEndTransaction();
}