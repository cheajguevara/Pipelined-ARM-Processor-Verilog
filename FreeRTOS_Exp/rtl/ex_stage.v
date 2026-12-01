//=============================================================================
// File Name:    ex_stage.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  Execution stage: ALU, Val2 generator, branch adder, Status Register.
//=============================================================================
`timescale 1ns / 1ps

module ex_stage #(
    parameter ARM_COMPATIBLE = 0
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [3:0]  exe_cmd,
    input  wire        mem_r_en,
    input  wire        mem_w_en,
    input  wire        is_bl,
    input  wire        is_bx,
    input  wire        is_mrs,
    input  wire [31:0] mrs_val,
    input  wire        mem_u_add,
    input  wire [31:0] pc,
    input  wire [31:0] val_rn,
    input  wire [31:0] val_rm,
    input  wire        imm,
    input  wire [11:0] shift_operand,
    input  wire [31:0] signed_imm_24,
    input  wire        s,
    input  wire [3:0]  sr,
    input  wire        restore_flags,
    input  wire [3:0]  saved_flags,

    output wire [31:0] alu_result,
    output wire [31:0] val2_out,
    output wire [31:0] mem_wb_addr,
    output wire [31:0] branch_addr,
    output wire [3:0]  status_out,
    output wire [3:0]  status_next
);
    wire is_mem_inst = mem_r_en | mem_w_en;
    wire [31:0] val2;
    wire [31:0] raw_alu_res;
    wire n, z, c, v;

    val2_generator val2_gen (
        .val_rm(val_rm),
        .shift_operand(shift_operand),
        .imm(imm),
        .mem_inst(is_mem_inst),
        .val2(val2)
    );

    alu execution_alu (
        .exe_cmd(exe_cmd),
        .val1(val_rn),
        .val2(val2),
        .cin(sr[2]), // C flag
        .alu_res(raw_alu_res),
        .c(c),
        .n(n),
        .z(z),
        .v(v)
    );

    assign val2_out    = val2;
    assign mem_wb_addr = mem_u_add ? (val_rn + val2) : (val_rn - val2);
    assign alu_result  = is_bl  ? (pc << 2) :
                         is_bx  ? val_rm :
                         is_mrs ? mrs_val : raw_alu_res;

    adder branch_target_adder (
        .inA(pc + (ARM_COMPATIBLE ? 32'd1 : 32'd0)),
        .inB(signed_imm_24),
        .out(branch_addr)
    );

    assign status_next = {z, c, n, v};

    status_register sr_inst (
        .clk(clk),
        .rst(rst),
        .s_en(s),
        .status_in(status_next),
        .restore(restore_flags),
        .restored_status(saved_flags),
        .status_out(status_out)
    );
endmodule
