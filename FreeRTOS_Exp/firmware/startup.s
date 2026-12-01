    PRESERVE8
    AREA    RESET, CODE, READONLY
    ARM

    ENTRY
    EXPORT  Reset_Handler
    IMPORT  main
    IMPORT  vPortYieldProcessor
    IMPORT  vPortIRQHandler
    IMPORT  |Image$$RW_IRAM1$$ZI$$Base|
    IMPORT  |Image$$RW_IRAM1$$ZI$$Limit|

    B       Reset_Handler           ; 0x00 Reset
    B       .                       ; 0x04 Undefined Instruction
    B       vPortYieldProcessor     ; 0x08 SWI
    B       .                       ; 0x0C Prefetch Abort
    B       .                       ; 0x10 Data Abort
    NOP                             ; 0x14 Reserved
    B       vPortIRQHandler         ; 0x18 IRQ
    B       .                       ; 0x1C FIQ

Reset_Handler
    ; Set IRQ mode stack
    MSR     CPSR_c, #0xD2
    LDR     SP, =0x0000F000

    ; Set SVC mode stack (and stay in SVC with IRQ masked)
    MSR     CPSR_c, #0xD3
    LDR     SP, =0x0000FC00

    ; Zero-initialize .bss (ZI) section
    LDR     R0, =|Image$$RW_IRAM1$$ZI$$Base|
    LDR     R1, =|Image$$RW_IRAM1$$ZI$$Limit|
    MOV     R2, #0
zero_loop
    CMP     R0, R1
    BGE     zero_done
    STR     R2, [R0], #4
    B       zero_loop
zero_done

    BL      main
    B       .

    END
