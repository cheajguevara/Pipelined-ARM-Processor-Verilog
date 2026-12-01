//=============================================================================
// File Name:    id_stage.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  Instruction Decode stage: Controller, Banked RF, Condition Check.
//=============================================================================
`timescale 1ns / 1ps

module id_stage #(
    parameter ARM_COMPATIBLE = 0
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] instruction,
    input  wire [31:0] pc_id,
    input  wire [31:0] result_wb,
    input  wire        write_back_en,
    input  wire [3:0]  dest_wb,
    input  wire        wb2_en,
    input  wire [3:0]  wb2_dest,
    input  wire [31:0] wb2_data,
    input  wire [3:0]  rf_src3,
    input  wire        hazard,
    input  wire [3:0]  sr,
    input  wire [4:0]  cpsr_mode,
    input  wire        rf_force_user,
    input  wire        irq_mode,
    input  wire        irq_save_lr,
    input  wire [31:0] irq_return_addr,
    input  wire        svc_save_lr,
    input  wire [31:0] svc_return_addr,
    output wire [31:0] irq_lr,
    output wire [31:0] svc_lr,
    output wire [31:0] rf_reg3,

    output wire        wb_en,
    output wire        mem_r_en,
    output wire        mem_w_en,
    output wire        b,
    output wire        s,
    output wire [3:0]  exe_cmd,
    output wire [31:0] val_rn,
    output wire [31:0] val_rm,
    output wire        imm,
    output wire [11:0] shift_operand,
    output wire [23:0] signed_imm_24,
    output wire [3:0]  dest,
    output wire [3:0]  src1,
    output wire [3:0]  src2,
    output wire        two_src,
    output wire        cond_met,
    output wire        is_bl,
    output wire        is_bx,
    output wire        is_mrs,
    output wire        is_msr,
    output wire        is_msr_raw,
    output wire        is_swi,
    output wire        is_ldm_stm,
    output wire        mem_byte,
    output wire        mem_wb,
    output wire        mem_u_add,
    output wire        msr_spsr,
    output wire        mrs_spsr
);
    wire sel_bubble_mux;
    wire [3:0] src2_mux_out;
    wire [8:0] ct_signals_out;
    wire [8:0] bubble_mux_out;
    wire ct_wb_en, ct_mem_r_en, ct_mem_w_en, ct_b, ct_s;
    wire [3:0] ct_exe_cmd;
    wire ct_is_bl, ct_is_bx, ct_is_mrs, ct_is_msr, ct_is_swi, ct_is_ldm_stm;
    wire ct_mem_byte, ct_mem_wb;

    assign ct_signals_out = {ct_wb_en, ct_mem_r_en, ct_mem_w_en, ct_b, ct_s, ct_exe_cmd};

    // Two-source requirement: DP register (I=0), STR, BX, MSR(reg), or Mem register offset (mode=01, I=1)
    assign two_src = (instruction[27:26] == 2'b00 && !instruction[25]) ||
                     (instruction[27:26] == 2'b01 && instruction[25]) ||
                     ct_mem_w_en || ct_is_bx;

    // Condition check
    condition_check cond_checker (
        .cond(instruction[31:28]),
        .status(sr),
        .cond_met(cond_met)
    );

    // Bubble injection multiplexer selector
    assign sel_bubble_mux = (~cond_met) | hazard | ct_is_ldm_stm | ct_is_swi;

    // For STR, source 2 is Rd (instruction[15:12]); otherwise Rm (instruction[3:0])
    mux2to1_4 src2_selector (
        .inA(instruction[3:0]),
        .inB(instruction[15:12]),
        .sel(ct_mem_w_en),
        .out(src2_mux_out)
    );

    // Bubble multiplexer: injects zero control signals on condition failure, hazard, or micro-FSM trap
    mux2to1_9 control_bubble_mux (
        .inA(ct_signals_out),
        .inB(9'd0),
        .sel(sel_bubble_mux),
        .out(bubble_mux_out)
    );

    // pc_id is already (pc_current + 1) in words; ARM PC+8 is (pc_id << 2) + 4
    wire [31:0] pc_plus_8 = (pc_id << 2) + 32'd4;

    register_file reg_file (
        .clk(clk),
        .rst(rst),
        .src1(instruction[19:16]),
        .src2(src2_mux_out),
        .src3(rf_src3),
        .dest_wb(dest_wb),
        .result_wb(result_wb),
        .write_back_en(write_back_en),
        .wb2_en(wb2_en),
        .wb2_dest(wb2_dest),
        .wb2_data(wb2_data),
        .cpsr_mode(cpsr_mode),
        .rf_force_user(rf_force_user),
        .irq_mode(irq_mode),
        .irq_save_lr(irq_save_lr),
        .irq_return_addr(irq_return_addr),
        .svc_save_lr(svc_save_lr),
        .svc_return_addr(svc_return_addr),
        .pc_plus_8(pc_plus_8),
        .reg1(val_rn),
        .reg2(val_rm),
        .reg3(rf_reg3),
        .irq_lr(irq_lr),
        .svc_lr(svc_lr)
    );

    controller #(.ARM_COMPATIBLE(ARM_COMPATIBLE)) main_ctrl (
        .cond(instruction[31:28]),
        .mode(instruction[27:26]),
        .opcode(instruction[24:21]),
        .mem_reg_offset(instruction[25]),
        .s_in(instruction[20]),
        .instruction(instruction),
        .wb_en(ct_wb_en),
        .mem_r_en(ct_mem_r_en),
        .mem_w_en(ct_mem_w_en),
        .exe_cmd(ct_exe_cmd),
        .b(ct_b),
        .s_out(ct_s),
        .is_bl(ct_is_bl),
        .is_bx(ct_is_bx),
        .is_mrs(ct_is_mrs),
        .is_msr(ct_is_msr),
        .is_swi(ct_is_swi),
        .is_ldm_stm(ct_is_ldm_stm),
        .mem_byte(ct_mem_byte),
        .mem_wb(ct_mem_wb)
    );

    assign {wb_en, mem_r_en, mem_w_en, b, s, exe_cmd} = bubble_mux_out;
    assign is_bl         = (!sel_bubble_mux) & ct_is_bl;
    assign is_bx         = (!sel_bubble_mux) & ct_is_bx;
    assign is_mrs        = (!sel_bubble_mux) & ct_is_mrs;
    assign is_msr        = (!sel_bubble_mux) & ct_is_msr;
    assign is_msr_raw    = cond_met & ct_is_msr;
    assign is_swi        = cond_met & ct_is_swi;
    assign is_ldm_stm    = cond_met & ct_is_ldm_stm;
    assign mem_byte      = (!sel_bubble_mux) & ct_mem_byte;
    assign mem_wb        = (!sel_bubble_mux) & ct_mem_wb;
    assign mem_u_add     = instruction[23];
    assign msr_spsr      = instruction[22];
    assign mrs_spsr      = instruction[22];

    assign imm           = instruction[25];
    assign shift_operand = instruction[11:0];
    assign signed_imm_24 = instruction[23:0];
    assign dest          = ct_is_bl ? 4'd14 : instruction[15:12];
    assign src1          = instruction[19:16];
    assign src2          = src2_mux_out;
endmodule
