//=============================================================================
// File Name:    id_ex_reg.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  ID/EX Pipeline Register.
//=============================================================================
`timescale 1ns / 1ps

module id_ex_reg (
    input  wire        clk,
    input  wire        rst,
    input  wire        freeze,
    input  wire        flush,
    input  wire        wb_en_in,
    input  wire        mem_r_en_in,
    input  wire        mem_w_en_in,
    input  wire        b_in,
    input  wire        s_in,
    input  wire        imm_in,
    input  wire [3:0]  exe_cmd_in,
    input  wire [31:0] pc_in,
    input  wire [31:0] val_rn_in,
    input  wire [31:0] val_rm_in,
    input  wire [11:0] shift_operand_in,
    input  wire [23:0] signed_imm_24_in,
    input  wire [3:0]  dest_in,
    input  wire [3:0]  sr_in,
    input  wire [3:0]  src1_in,
    input  wire [3:0]  src2_in,
    input  wire        is_bl_in,
    input  wire        is_bx_in,
    input  wire        is_mrs_in,
    input  wire        is_msr_in,
    input  wire        mem_byte_in,
    input  wire        mem_wb_in,
    input  wire        mem_u_add_in,
    input  wire        msr_spsr_in,
    input  wire        mrs_spsr_in,

    output reg         wb_en_out,
    output reg         mem_r_en_out,
    output reg         mem_w_en_out,
    output reg         b_out,
    output reg         s_out,
    output reg         imm_out,
    output reg  [3:0]  exe_cmd_out,
    output reg  [31:0] pc_out,
    output reg  [31:0] val_rn_out,
    output reg  [31:0] val_rm_out,
    output reg  [11:0] shift_operand_out,
    output reg  [31:0] signed_imm_24_out,
    output reg  [3:0]  dest_out,
    output reg  [3:0]  sr_out,
    output reg  [3:0]  src1_out,
    output reg  [3:0]  src2_out,
    output reg         is_bl_out,
    output reg         is_bx_out,
    output reg         is_mrs_out,
    output reg         is_msr_out,
    output reg         mem_byte_out,
    output reg         mem_wb_out,
    output reg         mem_u_add_out,
    output reg         msr_spsr_out,
    output reg         mrs_spsr_out
);
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            {wb_en_out, mem_r_en_out, mem_w_en_out, b_out, s_out, imm_out} <= 6'd0;
            {exe_cmd_out, dest_out, sr_out, src1_out, src2_out} <= 20'd0;
            {pc_out, val_rn_out, val_rm_out, signed_imm_24_out} <= 128'd0;
            shift_operand_out <= 12'd0;
            {is_bl_out, is_bx_out, is_mrs_out, is_msr_out, mem_byte_out, mem_wb_out, mem_u_add_out, msr_spsr_out, mrs_spsr_out} <= 9'd0;
        end else if (!freeze) begin
            if (flush) begin
                {wb_en_out, mem_r_en_out, mem_w_en_out, b_out, s_out, imm_out} <= 6'd0;
                {exe_cmd_out, dest_out, sr_out, src1_out, src2_out} <= 20'd0;
                {pc_out, val_rn_out, val_rm_out, signed_imm_24_out} <= 128'd0;
                shift_operand_out <= 12'd0;
                {is_bl_out, is_bx_out, is_mrs_out, is_msr_out, mem_byte_out, mem_wb_out, mem_u_add_out, msr_spsr_out, mrs_spsr_out} <= 9'd0;
            end else begin
                wb_en_out         <= wb_en_in;
                mem_r_en_out      <= mem_r_en_in;
                mem_w_en_out      <= mem_w_en_in;
                b_out             <= b_in;
                s_out             <= s_in;
                imm_out           <= imm_in;
                exe_cmd_out       <= exe_cmd_in;
                pc_out            <= pc_in;
                val_rn_out        <= val_rn_in;
                val_rm_out        <= val_rm_in;
                shift_operand_out <= shift_operand_in;
                signed_imm_24_out <= {{8{signed_imm_24_in[23]}}, signed_imm_24_in};
                dest_out          <= dest_in;
                sr_out            <= sr_in;
                src1_out          <= src1_in;
                src2_out          <= src2_in;
                is_bl_out         <= is_bl_in;
                is_bx_out         <= is_bx_in;
                is_mrs_out        <= is_mrs_in;
                is_msr_out        <= is_msr_in;
                mem_byte_out      <= mem_byte_in;
                mem_wb_out        <= mem_wb_in;
                mem_u_add_out     <= mem_u_add_in;
                msr_spsr_out      <= msr_spsr_in;
                mrs_spsr_out      <= mrs_spsr_in;
            end
        end
    end
endmodule
