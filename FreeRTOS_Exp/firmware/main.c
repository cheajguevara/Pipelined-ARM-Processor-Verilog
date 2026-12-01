#include <stdint.h>
#include <stddef.h>
#include "FreeRTOS.h"
#include "task.h"

#define UART_REG (*(volatile uint32_t *)0x10000000U)

/* Minimal libc helpers so we don't pull in Keil semihosting */
void *memset(void *dst, int c, size_t n)
{
    uint8_t *p = (uint8_t *)dst;
    while (n--) {
        *p++ = (uint8_t)c;
    }
    return dst;
}

void *memcpy(void *dst, const void *src, size_t n)
{
    uint8_t *d = (uint8_t *)dst;
    const uint8_t *s = (const uint8_t *)src;
    while (n--) {
        *d++ = *s++;
    }
    return dst;
}

static void uart_putc(char ch)
{
    while ((UART_REG & 1U) == 0U) {}
    UART_REG = (uint32_t)(uint8_t)ch;
}

static void uart_puts(const char *s)
{
    while (*s) {
        uart_putc(*s++);
    }
}

static void vTask1(void *pvParameters)
{
    (void)pvParameters;
    for (;;) {
        taskENTER_CRITICAL();
        uart_puts("Hello World from FreeRTOS ARM Task 1!\n");
        taskEXIT_CRITICAL();
        vTaskDelay(1);
    }
}

static void vTask2(void *pvParameters)
{
    (void)pvParameters;
    for (;;) {
        taskENTER_CRITICAL();
        uart_puts("Hello World from FreeRTOS ARM Task 2!\n");
        taskEXIT_CRITICAL();
        vTaskDelay(1);
    }
}

int main(void)
{
    uart_puts("Booting FreeRTOS on ARMv4T SoC...\n");

    xTaskCreate(vTask1, "Task1", configMINIMAL_STACK_SIZE, NULL, 1, NULL);
    xTaskCreate(vTask2, "Task2", configMINIMAL_STACK_SIZE, NULL, 1, NULL);

    vTaskStartScheduler();

    for (;;) {}
}
