//=============================================================================
// File Name:    controller.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  Main Control Unit decoding ARMv4T instructions.
//=============================================================================
`timescale 1ns / 1ps

module controller #(
    parameter ARM_COMPATIBLE = 0
) (
    input  wire [3:0]  cond,
    input  wire [1:0]  mode,
    input  wire [3:0]  opcode,
    input  wire        mem_reg_offset,
    input  wire        s_in,
    input  wire [31:0] instruction,
    output reg         wb_en,
    output reg         mem_r_en,
    output reg         mem_w_en,
    output reg  [3:0]  exe_cmd,
    output reg         b,
    output reg         s_out,
    output reg         is_bl,
    output reg         is_bx,
    output reg         is_mrs,
    output reg         is_msr,
    output reg         is_swi,
    output reg         is_ldm_stm,
    output reg         mem_byte,
    output reg         mem_wb
);
    wire is_bx_inst  = (instruction[27:4] == 24'h12FFF1);
    wire is_mrs_inst = (instruction[27:23] == 5'b00010) &&
                       (instruction[21:16] == 6'b001111) &&
                       (instruction[11:0]  == 12'd0);
    wire is_msr_imm  = (instruction[27:23] == 5'b00110) &&
                       (instruction[21:20] == 2'b10) &&
                       (instruction[15:12] == 4'hF);
    wire is_msr_reg  = (instruction[27:23] == 5'b00010) &&
                       (instruction[21:20] == 2'b10) &&
                       (instruction[15:12] == 4'hF) &&
                       (instruction[11:4]  == 8'd0);

    always @(*) begin
        {mem_r_en, mem_w_en, b, exe_cmd} = 7'd0;
        s_out      = s_in;
        wb_en      = 1'b0;
        is_bl      = 1'b0;
        is_bx      = 1'b0;
        is_mrs     = 1'b0;
        is_msr     = 1'b0;
        is_swi     = 1'b0;
        is_ldm_stm = 1'b0;
        mem_byte   = 1'b0;
        mem_wb     = 1'b0;

        case (mode)
            2'b00: begin // Data Processing / BX / MRS / MSR
                if (ARM_COMPATIBLE && is_bx_inst) begin
                    is_bx   = 1'b1;
                    s_out   = 1'b0;
                    exe_cmd = 4'b0001; // MOV val2 (Rm)
                end else if (ARM_COMPATIBLE && is_mrs_inst) begin
                    is_mrs  = 1'b1;
                    wb_en   = 1'b1;
                    s_out   = 1'b0;
                    exe_cmd = 4'b0001;
                end else if (ARM_COMPATIBLE && (is_msr_imm || is_msr_reg)) begin
                    is_msr  = 1'b1;
                    wb_en   = 1'b0;
                    s_out   = 1'b0;
                    exe_cmd = 4'b0001;
                end else begin
                    case (opcode)
                        4'b1101: begin wb_en = 1'b1; exe_cmd = 4'b0001; end // MOV
                        4'b1111: begin wb_en = 1'b1; exe_cmd = 4'b1001; end // MVN
                        4'b0100: begin wb_en = 1'b1; exe_cmd = 4'b0010; end // ADD
                        4'b0101: begin wb_en = 1'b1; exe_cmd = 4'b0011; end // ADC
                        4'b0010: begin wb_en = 1'b1; exe_cmd = 4'b0100; end // SUB
                        4'b0110: begin wb_en = 1'b1; exe_cmd = 4'b0101; end // SBC
                        4'b0011: begin wb_en = 1'b1; exe_cmd = 4'b1010; end // RSB
                        4'b0111: begin wb_en = 1'b1; exe_cmd = 4'b1011; end // RSC
                        4'b0000: begin wb_en = ARM_COMPATIBLE ? 1'b1 : (cond == 4'b1110); exe_cmd = 4'b0110; end // AND
                        4'b1100: begin wb_en = 1'b1; exe_cmd = 4'b0111; end // ORR
                        4'b0001: begin wb_en = 1'b1; exe_cmd = 4'b1000; end // EOR
                        4'b1110: begin wb_en = 1'b1; exe_cmd = 4'b1100; end // BIC
                        4'b1010: begin wb_en = 1'b0; exe_cmd = 4'b0100; end // CMP
                        4'b1011: begin wb_en = 1'b0; exe_cmd = 4'b0010; end // CMN
                        4'b1000: begin wb_en = 1'b0; exe_cmd = 4'b0110; end // TST
                        4'b1001: begin wb_en = 1'b0; exe_cmd = 4'b1000; end // TEQ
                        default: begin wb_en = 1'b0; exe_cmd = 4'b0000; end
                    endcase
                end
            end

            2'b01: begin // Memory Access (LDR / STR / LDRB / STRB)
                if (ARM_COMPATIBLE) begin
                    s_out    = 1'b0;
                    mem_byte = instruction[22]; // B bit
                    mem_wb   = instruction[21] || !instruction[24]; // W=1 or P=0 (post-index)
                    // Effective address: if P=1, Rn +/- offset; if P=0, Rn (PASS_A)
                    exe_cmd  = !instruction[24] ? 4'b1101 :
                               (instruction[23] ? 4'b0010 : 4'b0100);
                    if (s_in == 1'b1) begin
                        wb_en    = 1'b1;
                        mem_r_en = 1'b1;
                    end else begin
                        wb_en    = 1'b0;
                        mem_w_en = 1'b1;
                    end
                end else if (!mem_reg_offset && opcode == 4'b1100 || opcode == 4'b0100) begin
                    exe_cmd = 4'b0010;
                    if (s_in == 1'b1) begin
                        wb_en    = 1'b1;
                        mem_r_en = 1'b1;
                    end else begin
                        wb_en    = 1'b0;
                        mem_w_en = 1'b1;
                    end
                end
            end

            2'b10: begin // Branch (B / BL) or Block Transfer (LDM / STM)
                if (ARM_COMPATIBLE)
                    s_out = 1'b0;
                if (!ARM_COMPATIBLE || instruction[25]) begin
                    b     = 1'b1;
                    is_bl = ARM_COMPATIBLE && instruction[24];
                    wb_en = is_bl;
                end else begin
                    is_ldm_stm = 1'b1;
                end
            end

            2'b11: begin // SWI
                if (ARM_COMPATIBLE && instruction[24]) begin
                    is_swi = 1'b1;
                    s_out  = 1'b0;
                end
            end

            default: begin
                {mem_r_en, mem_w_en, b, exe_cmd, wb_en, s_out} = 9'd0;
            end
        endcase
    end
endmodule
