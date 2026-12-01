    PRESERVE8
    AREA    |.text|, CODE, READONLY
    ARM

    IMPORT  pxCurrentTCB
    IMPORT  vTaskSwitchContext
    IMPORT  vPortTickHandler

    EXPORT  vPortStartFirstTask
    EXPORT  vPortYieldProcessor
    EXPORT  vPortIRQHandler
    EXPORT  vPortYield
    EXPORT  vPortDisableInterrupts
    EXPORT  vPortEnableInterrupts

    MACRO
    portSAVE_CONTEXT
    STMDB   SP!, {R0}
    STMDB   SP, {SP}^
    NOP
    SUB     SP, SP, #4
    LDMIA   SP!, {R0}
    STMDB   R0!, {LR}
    MOV     LR, R0
    LDMIA   SP!, {R0}
    STMDB   LR, {R0-R14}^
    NOP
    SUB     LR, LR, #60
    MRS     R0, SPSR
    STMDB   LR!, {R0}
    LDR     R0, =pxCurrentTCB
    LDR     R0, [R0]
    STR     LR, [R0]
    MEND

    MACRO
    portRESTORE_CONTEXT
    LDR     R0, =pxCurrentTCB
    LDR     R0, [R0]
    LDR     LR, [R0]
    LDMIA   LR!, {R0}
    MSR     SPSR_cxsf, R0
    LDMIA   LR, {R0-R14}^
    NOP
    ADD     LR, LR, #60
    LDMIA   LR!, {PC}^
    MEND

vPortStartFirstTask
    portRESTORE_CONTEXT

vPortYield
    SWI     #0
    BX      LR

vPortYieldProcessor
    portSAVE_CONTEXT
    BL      vTaskSwitchContext
    portRESTORE_CONTEXT

vPortIRQHandler
    SUB     LR, LR, #4
    portSAVE_CONTEXT
    BL      vPortTickHandler
    portRESTORE_CONTEXT

vPortDisableInterrupts
    MRS     R0, CPSR
    ORR     R0, R0, #0x80
    MSR     CPSR_c, R0
    BX      LR

vPortEnableInterrupts
    MRS     R0, CPSR
    BIC     R0, R0, #0x80
    MSR     CPSR_c, R0
    BX      LR

    END
