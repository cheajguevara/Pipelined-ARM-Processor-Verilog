//=============================================================================
// File Name:    val2_generator.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  Generates ALU second operand (rotated imm, shift, mem offset).
//=============================================================================
`timescale 1ns / 1ps

module val2_generator (
    input  wire [31:0] val_rm,
    input  wire [11:0] shift_operand,
    input  wire        imm,
    input  wire        mem_inst, // Asserted for LDR / STR
    output reg  [31:0] val2
);
    wire [63:0] temp_rotate = {24'b0, shift_operand[7:0], 24'b0, shift_operand[7:0]};
    wire [63:0] temp_rm     = {val_rm, val_rm};

    always @(*) begin
        if (mem_inst && !imm) begin
            // Memory immediate offset: 12-bit immediate zero-extended
            val2 = {20'b0, shift_operand};
        end else if (!mem_inst && imm) begin
            // Data processing 32-bit immediate: rotate 8-bit imm right by 2 * rotate_imm
            val2 = temp_rotate[31 + (shift_operand[11:8] << 1) -: 32];
        end else begin
            // Register shifted operand (both DP I=0 and Mem I=1)
            case (shift_operand[6:5])
                2'b00: val2 = val_rm << shift_operand[11:7];               // LSL
                2'b01: val2 = (shift_operand[11:7] == 5'd0) ? 32'd0 : (val_rm >> shift_operand[11:7]); // LSR
                2'b10: val2 = (shift_operand[11:7] == 5'd0) ? {32{val_rm[31]}} : ($signed(val_rm) >>> shift_operand[11:7]); // ASR
                2'b11: val2 = (shift_operand[11:7] == 5'd0) ? val_rm : temp_rm[31 + shift_operand[11:7] -: 32]; // ROR
                default: val2 = val_rm;
            endcase
        end
    end
endmodule
