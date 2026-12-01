//=============================================================================
// File Name:    ex_mem_reg.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  EX/MEM Pipeline Register.
//=============================================================================
`timescale 1ns / 1ps

module ex_mem_reg (
    input  wire        clk,
    input  wire        rst,
    input  wire        freeze,
    input  wire        wb_en_in,
    input  wire        mem_r_en_in,
    input  wire        mem_w_en_in,
    input  wire        mem_byte_in,
    input  wire        rn_wb_en_in,
    input  wire [3:0]  rn_dest_in,
    input  wire [31:0] rn_wb_addr_in,
    input  wire [31:0] alu_result_in,
    input  wire [3:0]  sr_val_in,
    input  wire [3:0]  dest_in,
    input  wire [31:0] val_rm_in,

    output reg         wb_en_out,
    output reg         mem_r_en_out,
    output reg         mem_w_en_out,
    output reg         mem_byte_out,
    output reg         rn_wb_en_out,
    output reg  [3:0]  rn_dest_out,
    output reg  [31:0] rn_wb_addr_out,
    output reg  [31:0] alu_result_out,
    output reg  [3:0]  sr_val_out,
    output reg  [3:0]  dest_out,
    output reg  [31:0] val_rm_out
);
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            {wb_en_out, mem_r_en_out, mem_w_en_out, mem_byte_out, rn_wb_en_out} <= 5'd0;
            {dest_out, sr_val_out, rn_dest_out} <= 12'd0;
            {alu_result_out, val_rm_out, rn_wb_addr_out} <= 96'd0;
        end else if (!freeze) begin
            wb_en_out      <= wb_en_in;
            mem_r_en_out   <= mem_r_en_in;
            mem_w_en_out   <= mem_w_en_in;
            mem_byte_out   <= mem_byte_in;
            rn_wb_en_out   <= rn_wb_en_in;
            rn_dest_out    <= rn_dest_in;
            rn_wb_addr_out <= rn_wb_addr_in;
            alu_result_out <= alu_result_in;
            sr_val_out     <= sr_val_in;
            dest_out       <= dest_in;
            val_rm_out     <= val_rm_in;
        end
    end
endmodule
