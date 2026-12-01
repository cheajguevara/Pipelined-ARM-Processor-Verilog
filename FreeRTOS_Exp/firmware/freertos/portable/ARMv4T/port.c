#include "FreeRTOS.h"
#include "task.h"

#define portINITIAL_SPSR            ( ( StackType_t ) 0x1F ) /* System mode, ARM state, IRQ enabled */
#define portNO_CRITICAL_NESTING     ( ( uint32_t ) 0 )

/* CLINT-style timer registers in arm_soc.v */
#define TIMER_MTIME_LO              ( *( volatile uint32_t * ) 0x20000000U )
#define TIMER_MTIME_HI              ( *( volatile uint32_t * ) 0x20000004U )
#define TIMER_MTIMECMP_LO           ( *( volatile uint32_t * ) 0x20000008U )
#define TIMER_MTIMECMP_HI           ( *( volatile uint32_t * ) 0x2000000CU )

/* Fast tick interval for RTL simulation (1500 cycles per tick) */
#ifndef configSIM_TICK_CYCLES
#define configSIM_TICK_CYCLES       1500U
#endif

volatile uint32_t ulCriticalNesting = 9999UL;

extern void vPortStartFirstTask( void );

StackType_t *pxPortInitialiseStack( StackType_t *pxTopOfStack, TaskFunction_t pxCode, void *pvParameters )
{
    StackType_t *pxOriginalTOS = pxTopOfStack;

    pxTopOfStack--;
    *pxTopOfStack = ( StackType_t ) pxCode;          /* PC (return address) */
    pxTopOfStack--;
    *pxTopOfStack = ( StackType_t ) 0xAAAAAAAAU;     /* R14 (LR) */
    pxTopOfStack--;
    *pxTopOfStack = ( StackType_t ) pxOriginalTOS;   /* R13 (SP) */
    pxTopOfStack--;
    *pxTopOfStack = 0x12121212U;                     /* R12 */
    pxTopOfStack--;
    *pxTopOfStack = 0x11111111U;                     /* R11 */
    pxTopOfStack--;
    *pxTopOfStack = 0x10101010U;                     /* R10 */
    pxTopOfStack--;
    *pxTopOfStack = 0x09090909U;                     /* R9 */
    pxTopOfStack--;
    *pxTopOfStack = 0x08080808U;                     /* R8 */
    pxTopOfStack--;
    *pxTopOfStack = 0x07070707U;                     /* R7 */
    pxTopOfStack--;
    *pxTopOfStack = 0x06060606U;                     /* R6 */
    pxTopOfStack--;
    *pxTopOfStack = 0x05050505U;                     /* R5 */
    pxTopOfStack--;
    *pxTopOfStack = 0x04040404U;                     /* R4 */
    pxTopOfStack--;
    *pxTopOfStack = 0x03030303U;                     /* R3 */
    pxTopOfStack--;
    *pxTopOfStack = 0x02020202U;                     /* R2 */
    pxTopOfStack--;
    *pxTopOfStack = 0x01010101U;                     /* R1 */
    pxTopOfStack--;
    *pxTopOfStack = ( StackType_t ) pvParameters;    /* R0 */
    pxTopOfStack--;
    *pxTopOfStack = portINITIAL_SPSR;                /* SPSR (System mode, IRQ enabled) */

    return pxTopOfStack;
}

static void prvSetupTimerInterrupt( void )
{
    uint32_t now = TIMER_MTIME_LO;
    TIMER_MTIMECMP_HI = 0U;
    TIMER_MTIMECMP_LO = now + configSIM_TICK_CYCLES;
}

BaseType_t xPortStartScheduler( void )
{
    prvSetupTimerInterrupt();
    ulCriticalNesting = portNO_CRITICAL_NESTING;
    vPortStartFirstTask();
    return 0;
}

void vPortEndScheduler( void )
{
    for ( ;; ) {}
}

void vPortEnterCritical( void )
{
    portDISABLE_INTERRUPTS();
    ulCriticalNesting++;
}

void vPortExitCritical( void )
{
    if ( ulCriticalNesting > portNO_CRITICAL_NESTING )
    {
        ulCriticalNesting--;
        if ( ulCriticalNesting == portNO_CRITICAL_NESTING )
        {
            portENABLE_INTERRUPTS();
        }
    }
}

void vPortTickHandler( void )
{
    uint32_t next = TIMER_MTIMECMP_LO + configSIM_TICK_CYCLES;
    TIMER_MTIMECMP_HI = 0U;
    TIMER_MTIMECMP_LO = next;

    if ( xTaskIncrementTick() != pdFALSE )
    {
        vTaskSwitchContext();
    }
}
