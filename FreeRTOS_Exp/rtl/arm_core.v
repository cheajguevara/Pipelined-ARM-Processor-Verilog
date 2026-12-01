//=============================================================================
// File Name:    arm_core.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  Top-level 5-Stage Pipelined ARMv4T Core with SoC Bus, LDM/STM,
//               SWI, IRQ, BL/BX, and CPSR/SPSR support for FreeRTOS.
//=============================================================================
`timescale 1ns / 1ps

module arm_core #(
    parameter ARM_COMPATIBLE = 0,
    parameter IRQ_SUPPORT = 0,
    parameter SOC_BUS = 0
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        forwarding_en,
    input  wire [31:0] instruction_in,
    output wire [31:0] pc_out,

    // Legacy SRAM Bus Interface (used when SOC_BUS == 0)
    output wire [10:0] sram_addr,
    inout  wire [7:0]  sram_data,
    output wire        sram_cs_n,
    output wire        sram_oe_n,
    output wire        sram_we_n,

    // 32-bit SoC Data Bus Interface (used when SOC_BUS == 1)
    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    output wire [3:0]  mem_wstrb,
    output wire        mem_read,
    output wire        mem_write,
    input  wire [31:0] mem_rdata,
    input  wire        mem_ready,

    input  wire        irq,
    output wire        irq_active
);
    localparam MODE_USR = 5'b10000;
    localparam MODE_IRQ = 5'b10010;
    localparam MODE_SVC = 5'b10011;
    localparam MODE_SYS = 5'b11111;

    // Pipeline control wires
    wire branch_taken;
    wire [31:0] branch_addr_exe;
    wire [31:0] pc_current_if;
    wire [31:0] pc_plus_1_if;
    wire [31:0] pc_id;
    wire [31:0] instruction_id;

    wire hazard_stall, hazard_detected;
    wire sram_ready;
    wire bus_ready = SOC_BUS ? mem_ready : sram_ready;

    // Trap & micro-FSM state
    localparam IRQ_IDLE = 2'd0, IRQ_DRAIN = 2'd1, IRQ_HANDLER = 2'd2, IRQ_RETURN = 2'd3;
    localparam LDM_IDLE = 2'd0, LDM_DRAIN = 2'd1, LDM_STEP = 2'd2, LDM_DONE = 2'd3;
    localparam SWI_IDLE = 1'b0, SWI_DRAIN = 1'b1;

    reg [1:0]  irq_state;
    (* ASYNC_REG = "TRUE" *) reg irq_meta, irq_sync;
    reg        irq_save_lr;
    reg [31:0] irq_return_addr;
    reg [3:0]  irq_saved_flags;

    reg        swi_state;
    reg        svc_save_lr;
    reg [31:0] svc_return_addr;

    reg [1:0]  ldm_state;
    reg [31:0] ldm_inst;
    reg [31:0] ldm_rn_val;
    reg [15:0] ldm_rem_mask;
    reg [31:0] ldm_cur_addr;
    reg [31:0] ldm_end_rn;
    reg [31:0] ldm_pc_target;
    reg        ldm_pc_loaded;
    reg        ldm_done_pulse;

    // CPSR / SPSR registers
    reg [4:0]  cpsr_mode;
    reg        cpsr_i;
    reg [31:0] spsr_irq, spsr_svc;

    wire [31:0] irq_lr, svc_lr;
    wire [31:0] rf_reg3;
    wire [3:0]  status_flags_exe, status_flags_next, status_flags_id;

    // NZCV mapping: status_flags = {Z, C, N, V}
    wire [31:0] cpsr_full = {status_flags_id[1], status_flags_id[3], status_flags_id[2], status_flags_id[0],
                             20'd0, cpsr_i, 2'b00, cpsr_mode};
    wire [31:0] spsr_cur  = (cpsr_mode == MODE_IRQ) ? spsr_irq :
                            (cpsr_mode == MODE_SVC) ? spsr_svc : cpsr_full;

    wire ldm_busy = (ldm_state != LDM_IDLE);
    wire swi_busy = (swi_state != SWI_IDLE);
    wire ldm_start_req, swi_start_req;
    wire system_freeze     = ((hazard_stall | ldm_busy | swi_busy | ldm_start_req | swi_start_req) & ~pc_redirect) | (~bus_ready);
    wire freeze_all_stages = ~bus_ready;

    wire irq_cond_met;
    wire irq_entry_request, irq_return_request, pipeline_empty;
    wire irq_enter, irq_exit, irq_hold_fetch;
    wire swi_enter;
    wire pc_redirect;
    wire [31:0] pc_redirect_addr;

    initial begin
        if (IRQ_SUPPORT && !ARM_COMPATIBLE)
            $fatal(1, "IRQ_SUPPORT requires ARM_COMPATIBLE");
    end

    assign pc_out = pc_current_if;
    assign irq_active = IRQ_SUPPORT && !SOC_BUS && (irq_state == IRQ_HANDLER || irq_state == IRQ_RETURN);

    //-------------------------------------------------------------------------
    // 1. Instruction Fetch (IF) Stage
    //-------------------------------------------------------------------------
    if_stage if_stage_inst (
        .clk(clk),
        .rst(rst),
        .freeze(system_freeze),
        .hold_fetch(irq_hold_fetch),
        .branch_taken(pc_redirect),
        .branch_addr(pc_redirect_addr),
        .pc_current(pc_current_if),
        .pc_plus_1(pc_plus_1_if)
    );

    if_id_reg if_id_reg_inst (
        .clk(clk),
        .rst(rst),
        .freeze(system_freeze),
        .flush(pc_redirect | irq_hold_fetch),
        .pc_in(pc_plus_1_if),
        .instruction_in(instruction_in),
        .pc_out(pc_id),
        .instruction_out(instruction_id)
    );

    //-------------------------------------------------------------------------
    // 2. Instruction Decode (ID) Stage
    //-------------------------------------------------------------------------
    wire wb_en_id, mem_r_en_id, mem_w_en_id, b_id, s_id, imm_id, two_src_id;
    wire [3:0] exe_cmd_id, dest_id, src1_id, src2_id;
    wire [31:0] val_rn_id, val_rm_id;
    wire [11:0] shift_operand_id;
    wire [23:0] signed_imm_24_id;
    wire cond_met_id, is_bl_id, is_bx_id, is_mrs_id, is_msr_id, is_msr_raw_id, is_swi_id, is_ldm_stm_id;
    wire mem_byte_id, mem_wb_id, mem_u_add_id, msr_spsr_id, mrs_spsr_id;

    wire [31:0] wb_result_mux;
    wire wb_en_mem_wb;
    wire [3:0] dest_mem_wb;
    wire wb_en_mem, mem_r_en_mem, mem_w_en_mem;
    wire rn_wb_en_wb;
    wire [3:0] rn_dest_wb;
    wire [31:0] rn_wb_addr_wb;

    // LDM/STM register write port & read port
    reg        ldm_rf_wb_en;
    reg [3:0]  ldm_rf_wb_dest;
    reg [31:0] ldm_rf_wb_data;
    reg [3:0]  ldm_rf_src3;
    wire       ldm_force_user = ldm_busy && ldm_inst[22] && !ldm_inst[15];

    wire       wb2_en   = ldm_rf_wb_en | (!ldm_busy && rn_wb_en_wb);
    wire [3:0] wb2_dest = ldm_rf_wb_en ? ldm_rf_wb_dest : rn_dest_wb;
    wire [31:0] wb2_data = ldm_rf_wb_en ? ldm_rf_wb_data : rn_wb_addr_wb;

    id_stage #(.ARM_COMPATIBLE(ARM_COMPATIBLE)) id_stage_inst (
        .clk(clk),
        .rst(rst),
        .instruction(instruction_id),
        .pc_id(pc_id),
        .result_wb(wb_result_mux),
        .write_back_en(wb_en_mem_wb),
        .dest_wb(dest_mem_wb),
        .wb2_en(wb2_en),
        .wb2_dest(wb2_dest),
        .wb2_data(wb2_data),
        .rf_src3(ldm_rf_src3),
        .hazard(system_freeze | irq_return_request | pc_redirect | ldm_done_pulse |
                (irq_state == IRQ_DRAIN) | (irq_state == IRQ_RETURN) | (swi_state == SWI_DRAIN)),
        .sr(status_flags_id),
        .cpsr_mode(SOC_BUS ? cpsr_mode : MODE_SYS),
        .rf_force_user(ldm_force_user),
        .irq_mode(irq_active),
        .irq_save_lr(irq_save_lr),
        .irq_return_addr(irq_return_addr),
        .svc_save_lr(svc_save_lr),
        .svc_return_addr(svc_return_addr),
        .irq_lr(irq_lr),
        .svc_lr(svc_lr),
        .rf_reg3(rf_reg3),
        .wb_en(wb_en_id),
        .mem_r_en(mem_r_en_id),
        .mem_w_en(mem_w_en_id),
        .b(b_id),
        .s(s_id),
        .exe_cmd(exe_cmd_id),
        .val_rn(val_rn_id),
        .val_rm(val_rm_id),
        .imm(imm_id),
        .shift_operand(shift_operand_id),
        .signed_imm_24(signed_imm_24_id),
        .dest(dest_id),
        .src1(src1_id),
        .src2(src2_id),
        .two_src(two_src_id),
        .cond_met(cond_met_id),
        .is_bl(is_bl_id),
        .is_bx(is_bx_id),
        .is_mrs(is_mrs_id),
        .is_msr(is_msr_id),
        .is_msr_raw(is_msr_raw_id),
        .is_swi(is_swi_id),
        .is_ldm_stm(is_ldm_stm_id),
        .mem_byte(mem_byte_id),
        .mem_wb(mem_wb_id),
        .mem_u_add(mem_u_add_id),
        .msr_spsr(msr_spsr_id),
        .mrs_spsr(mrs_spsr_id)
    );

    // ID/EX Pipeline Register
    wire wb_en_ex, mem_r_en_ex, mem_w_en_ex, b_ex, s_ex, imm_ex;
    wire [3:0] exe_cmd_ex, dest_ex, sr_ex, src1_ex, src2_ex;
    wire [31:0] pc_ex, val_rn_ex, val_rm_ex, signed_imm_24_ex;
    wire [11:0] shift_operand_ex;
    wire is_bl_ex, is_bx_ex, is_mrs_ex, is_msr_ex;
    wire mem_byte_ex, mem_wb_ex, mem_u_add_ex, msr_spsr_ex, mrs_spsr_ex;

    assign status_flags_id = (ARM_COMPATIBLE && s_ex && !(wb_en_ex && dest_ex == 4'd15))
        ? status_flags_next : status_flags_exe;
    assign branch_taken = b_ex && (!IRQ_SUPPORT || bus_ready);

    // EX-stage PC writes (BX Rm, MOV pc, lr, SUBS pc, lr, #4, etc.)
    wire ex_pc_write  = ARM_COMPATIBLE && (is_bx_ex || (wb_en_ex && dest_ex == 4'd15)) && bus_ready;
    wire ex_spsr_rest = ARM_COMPATIBLE && wb_en_ex && (dest_ex == 4'd15) && s_ex && bus_ready;

    // MEM-stage LDR pc, [...]
    wire mem_pc_load;

    wire ex_rn_wb_en, rn_wb_en_mem;
    wire [3:0] rn_dest_mem;
    wire rn_wb_hazard = (ex_rn_wb_en   && (src1_id == src1_ex   || (two_src_id && src2_id == src1_ex))) ||
                        (rn_wb_en_mem  && (src1_id == rn_dest_mem || (two_src_id && src2_id == rn_dest_mem))) ||
                        (rn_wb_en_wb   && (src1_id == rn_dest_wb  || (two_src_id && src2_id == rn_dest_wb)));

    wire msr_drain_stall = SOC_BUS && is_msr_raw_id &&
        (wb_en_ex || wb_en_mem || wb_en_mem_wb || rn_wb_en_mem || rn_wb_en_wb);

    assign hazard_stall = (irq_state == IRQ_DRAIN || irq_state == IRQ_RETURN || swi_state == SWI_DRAIN || pc_redirect)
        ? 1'b0 : (hazard_detected || rn_wb_hazard || msr_drain_stall);

    condition_check irq_return_condition (
        .cond(instruction_id[31:28]),
        .status(status_flags_id),
        .cond_met(irq_cond_met)
    );

    wire legacy_irq_req = IRQ_SUPPORT && !SOC_BUS && irq_state == IRQ_IDLE &&
        irq_sync && !system_freeze;
    wire soc_irq_req    = IRQ_SUPPORT && SOC_BUS && !cpsr_i && irq_state == IRQ_IDLE &&
        irq_sync && !system_freeze && !ldm_busy && !swi_busy;

    assign irq_entry_request = legacy_irq_req || soc_irq_req;
    assign irq_return_request = IRQ_SUPPORT && !SOC_BUS && irq_state == IRQ_HANDLER &&
        instruction_id[27:0] == 28'h25ef004 && irq_cond_met &&
        !system_freeze && !branch_taken && !ex_pc_write;

    assign ldm_start_req = SOC_BUS && is_ldm_stm_id && !ldm_busy && !swi_busy && !ldm_done_pulse && !hazard_stall && !pc_redirect;
    assign swi_start_req = SOC_BUS && is_swi_id     && !ldm_busy && !swi_busy && !ldm_done_pulse && !hazard_stall && !pc_redirect;

    assign irq_hold_fetch = irq_entry_request || irq_return_request ||
        irq_state == IRQ_DRAIN || irq_state == IRQ_RETURN ||
        swi_state == SWI_DRAIN || swi_start_req;

    assign pipeline_empty = bus_ready && !wb_en_ex && !mem_r_en_ex &&
        !mem_w_en_ex && !b_ex && !s_ex && !ex_pc_write &&
        !wb_en_mem && !mem_r_en_mem && !mem_w_en_mem && !wb_en_mem_wb;

    assign irq_enter = IRQ_SUPPORT && irq_state == IRQ_DRAIN && pipeline_empty;
    assign irq_exit  = IRQ_SUPPORT && !SOC_BUS && irq_state == IRQ_RETURN && pipeline_empty;
    assign swi_enter = (swi_state == SWI_DRAIN) && pipeline_empty;

    wire ldm_pc_redirect = ldm_done_pulse && ldm_pc_loaded;
    wire ldm_spsr_rest   = ldm_done_pulse && ldm_pc_loaded && ldm_inst[22];

    wire [31:0] alu_result_ex;
    wire [31:0] mem_rdata_eff;

    assign pc_redirect = irq_enter | irq_exit | swi_enter | branch_taken |
                         ex_pc_write | mem_pc_load | ldm_pc_redirect;

    assign pc_redirect_addr = irq_enter       ? 32'd6 :
                              swi_enter       ? 32'd2 :
                              irq_exit        ? ((irq_lr - 32'd4) >> 2) :
                              branch_taken    ? branch_addr_exe :
                              mem_pc_load     ? mem_rdata_eff[31:2] :
                              ldm_pc_redirect ? ldm_pc_target[31:2] :
                                                alu_result_ex[31:2];

    //-------------------------------------------------------------------------
    // LDM / STM Micro-FSM Helpers
    //-------------------------------------------------------------------------
    function [4:0] popcount16;
        input [15:0] m;
        integer k;
        begin
            popcount16 = 5'd0;
            for (k = 0; k < 16; k = k + 1)
                popcount16 = popcount16 + m[k];
        end
    endfunction

    function [3:0] lowest_bit16;
        input [15:0] m;
        integer k;
        begin
            lowest_bit16 = 4'd0;
            for (k = 15; k >= 0; k = k - 1)
                if (m[k]) lowest_bit16 = k[3:0];
        end
    endfunction

    wire [4:0]  ldm_cnt       = popcount16(instruction_id[15:0]);
    wire [31:0] ldm_bytes     = {25'd0, ldm_cnt, 2'b00};
    wire [31:0] ldm_start_val = instruction_id[23] ?
                                (instruction_id[24] ? (val_rn_id + 32'd4) : val_rn_id) :
                                (instruction_id[24] ? (val_rn_id - ldm_bytes) : (val_rn_id - ldm_bytes + 32'd4));
    wire [31:0] ldm_end_val   = instruction_id[23] ? (val_rn_id + ldm_bytes) : (val_rn_id - ldm_bytes);
    wire [3:0]  ldm_cur_reg   = lowest_bit16(ldm_rem_mask);

    always @(*) begin
        ldm_rf_wb_en   = 1'b0;
        ldm_rf_wb_dest = 4'd0;
        ldm_rf_wb_data = 32'd0;
        ldm_rf_src3    = ldm_cur_reg;
        if (ldm_state == LDM_STEP && ldm_inst[20] && ldm_cur_reg != 4'd15) begin
            ldm_rf_wb_en   = 1'b1;
            ldm_rf_wb_dest = ldm_cur_reg;
            ldm_rf_wb_data = mem_rdata_eff;
        end else if (ldm_done_pulse && ldm_inst[21] && !(ldm_inst[20] && ldm_inst[ldm_inst[19:16]])) begin
            ldm_rf_wb_en   = 1'b1;
            ldm_rf_wb_dest = ldm_inst[19:16];
            ldm_rf_wb_data = ldm_end_rn;
        end
    end

    //-------------------------------------------------------------------------
    // Trap, LDM/STM, and CPSR/SPSR Sequential Control
    //-------------------------------------------------------------------------
    wire [3:0] spsr_flags_restore = {spsr_cur[30], spsr_cur[29], spsr_cur[31], spsr_cur[28]};
    wire [31:0] val2_out_ex;
    wire msr_cpsr_c = ARM_COMPATIBLE && is_msr_ex && !msr_spsr_ex && shift_operand_ex[0] == 1'b0 ? 1'b0 : 1'b0;
    wire msr_update_cpsr_c = ARM_COMPATIBLE && is_msr_ex && !msr_spsr_ex && bus_ready;
    wire msr_update_spsr_c = ARM_COMPATIBLE && is_msr_ex &&  msr_spsr_ex && bus_ready;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            irq_meta        <= 1'b0;
            irq_sync        <= 1'b0;
            irq_state       <= IRQ_IDLE;
            irq_save_lr     <= 1'b0;
            irq_return_addr <= 32'd0;
            irq_saved_flags <= 4'd0;
            swi_state       <= SWI_IDLE;
            svc_save_lr     <= 1'b0;
            svc_return_addr <= 32'd0;
            ldm_state       <= LDM_IDLE;
            ldm_inst        <= 32'd0;
            ldm_rn_val      <= 32'd0;
            ldm_rem_mask    <= 16'd0;
            ldm_cur_addr    <= 32'd0;
            ldm_end_rn      <= 32'd0;
            ldm_pc_target   <= 32'd0;
            ldm_pc_loaded   <= 1'b0;
            ldm_done_pulse  <= 1'b0;
            cpsr_mode       <= SOC_BUS ? MODE_SVC : MODE_SYS;
            cpsr_i          <= SOC_BUS ? 1'b1 : 1'b0;
            spsr_irq        <= 32'd0;
            spsr_svc        <= 32'd0;
        end else begin
            irq_meta       <= irq;
            irq_sync       <= irq_meta;
            irq_save_lr    <= 1'b0;
            svc_save_lr    <= 1'b0;
            ldm_done_pulse <= 1'b0;

            // CPSR / SPSR updates from MSR or exception return
            if (msr_update_cpsr_c) begin
                cpsr_i    <= val2_out_ex[7];
                cpsr_mode <= val2_out_ex[4:0];
            end
            if (msr_update_spsr_c) begin
                if (cpsr_mode == MODE_IRQ) spsr_irq <= val2_out_ex;
                else if (cpsr_mode == MODE_SVC) spsr_svc <= val2_out_ex;
            end
            if (SOC_BUS && (ex_spsr_rest || ldm_spsr_rest)) begin
                cpsr_i    <= spsr_cur[7];
                cpsr_mode <= spsr_cur[4:0];
            end

            // IRQ State Machine
            case (irq_state)
                IRQ_IDLE: if (irq_entry_request) irq_state <= IRQ_DRAIN;
                IRQ_DRAIN: if (irq_enter) begin
                    irq_return_addr <= (pc_current_if << 2) + 32'd4;
                    irq_saved_flags <= status_flags_exe;
                    irq_save_lr     <= 1'b1;
                    if (SOC_BUS) begin
                        spsr_irq  <= cpsr_full;
                        cpsr_i    <= 1'b1;
                        cpsr_mode <= MODE_IRQ;
                        irq_state <= IRQ_IDLE;
                    end else begin
                        irq_state <= IRQ_HANDLER;
                    end
                end
                IRQ_HANDLER: if (irq_return_request) irq_state <= IRQ_RETURN;
                IRQ_RETURN: if (irq_exit) irq_state <= IRQ_IDLE;
                default: irq_state <= IRQ_IDLE;
            endcase

            // SWI State Machine
            case (swi_state)
                SWI_IDLE: begin
                    if (swi_start_req)
                        swi_state <= SWI_DRAIN;
                end
                SWI_DRAIN: begin
                    if (swi_enter) begin
                        svc_return_addr <= (pc_id << 2);
                        svc_save_lr     <= 1'b1;
                        spsr_svc        <= cpsr_full;
                        cpsr_i          <= 1'b1;
                        cpsr_mode       <= MODE_SVC;
                        swi_state       <= SWI_IDLE;
                    end
                end
            endcase

            // LDM / STM Micro-FSM
            case (ldm_state)
                LDM_IDLE: begin
                    if (ldm_start_req) begin
                        ldm_inst      <= instruction_id;
                        ldm_rem_mask  <= instruction_id[15:0];
                        ldm_pc_loaded <= 1'b0;
                        ldm_state     <= LDM_DRAIN;
                    end
                end
                LDM_DRAIN: begin
                    if (pipeline_empty) begin
                        ldm_rn_val   <= val_rn_id;
                        ldm_cur_addr <= ldm_start_val;
                        ldm_end_rn   <= ldm_end_val;
                        if (ldm_rem_mask == 16'd0) begin
                            ldm_done_pulse <= 1'b1;
                            ldm_state      <= LDM_IDLE;
                        end else begin
                            ldm_state <= LDM_STEP;
                        end
                    end
                end
                LDM_STEP: begin
                    if (bus_ready) begin
                        if (ldm_inst[20] && ldm_cur_reg == 4'd15) begin
                            ldm_pc_target <= mem_rdata_eff;
                            ldm_pc_loaded <= 1'b1;
                        end
                        ldm_rem_mask <= ldm_rem_mask & ~(16'd1 << ldm_cur_reg);
                        ldm_cur_addr <= ldm_cur_addr + 32'd4;
                        if ((ldm_rem_mask & ~(16'd1 << ldm_cur_reg)) == 16'd0) begin
                            ldm_done_pulse <= 1'b1;
                            ldm_state      <= LDM_IDLE;
                        end
                    end
                end
                default: ldm_state <= LDM_IDLE;
            endcase
        end
    end

    id_ex_reg id_ex_reg_inst (
        .clk(clk),
        .rst(rst),
        .freeze(freeze_all_stages),
        .flush(pc_redirect),
        .wb_en_in(wb_en_id),
        .mem_r_en_in(mem_r_en_id),
        .mem_w_en_in(mem_w_en_id),
        .b_in(b_id),
        .s_in(s_id),
        .imm_in(imm_id),
        .exe_cmd_in(exe_cmd_id),
        .pc_in(pc_id),
        .val_rn_in(val_rn_id),
        .val_rm_in(val_rm_id),
        .shift_operand_in(shift_operand_id),
        .signed_imm_24_in(signed_imm_24_id),
        .dest_in(dest_id),
        .sr_in(status_flags_id),
        .src1_in(src1_id),
        .src2_in(src2_id),
        .is_bl_in(is_bl_id),
        .is_bx_in(is_bx_id),
        .is_mrs_in(is_mrs_id),
        .is_msr_in(is_msr_id),
        .mem_byte_in(mem_byte_id),
        .mem_wb_in(mem_wb_id),
        .mem_u_add_in(mem_u_add_id),
        .msr_spsr_in(msr_spsr_id),
        .mrs_spsr_in(mrs_spsr_id),
        .wb_en_out(wb_en_ex),
        .mem_r_en_out(mem_r_en_ex),
        .mem_w_en_out(mem_w_en_ex),
        .b_out(b_ex),
        .s_out(s_ex),
        .imm_out(imm_ex),
        .exe_cmd_out(exe_cmd_ex),
        .pc_out(pc_ex),
        .val_rn_out(val_rn_ex),
        .val_rm_out(val_rm_ex),
        .shift_operand_out(shift_operand_ex),
        .signed_imm_24_out(signed_imm_24_ex),
        .dest_out(dest_ex),
        .sr_out(sr_ex),
        .src1_out(src1_ex),
        .src2_out(src2_ex),
        .is_bl_out(is_bl_ex),
        .is_bx_out(is_bx_ex),
        .is_mrs_out(is_mrs_ex),
        .is_msr_out(is_msr_ex),
        .mem_byte_out(mem_byte_ex),
        .mem_wb_out(mem_wb_ex),
        .mem_u_add_out(mem_u_add_ex),
        .msr_spsr_out(msr_spsr_ex),
        .mrs_spsr_out(mrs_spsr_ex)
    );

    //-------------------------------------------------------------------------
    // 3. Execution (EX) Stage & Forwarding Multiplexers
    //-------------------------------------------------------------------------
    wire [1:0] sel_fwd_src1, sel_fwd_src2;
    wire [31:0] alu_result_mem;
    wire [31:0] val1_fwd, val2_fwd;
    wire [31:0] mem_wb_addr_ex;

    mux3to1_32 fwd_mux1 (
        .a(val_rn_ex),
        .b(alu_result_mem),
        .c(wb_result_mux),
        .sel(sel_fwd_src1),
        .out(val1_fwd)
    );

    mux3to1_32 fwd_mux2 (
        .a(val_rm_ex),
        .b(alu_result_mem),
        .c(wb_result_mux),
        .sel(sel_fwd_src2),
        .out(val2_fwd)
    );

    wire        restore_flags_eff = SOC_BUS ? (ex_spsr_rest || ldm_spsr_rest) : irq_exit;
    wire [3:0]  saved_flags_eff   = SOC_BUS ? spsr_flags_restore : irq_saved_flags;
    wire [31:0] mrs_val_ex        = mrs_spsr_ex ? spsr_cur : cpsr_full;

    ex_stage #(.ARM_COMPATIBLE(ARM_COMPATIBLE)) ex_stage_inst (
        .clk(clk),
        .rst(rst),
        .exe_cmd(exe_cmd_ex),
        .mem_r_en(mem_r_en_ex),
        .mem_w_en(mem_w_en_ex),
        .is_bl(is_bl_ex),
        .is_bx(is_bx_ex),
        .is_mrs(is_mrs_ex),
        .mrs_val(mrs_val_ex),
        .mem_u_add(mem_u_add_ex),
        .pc(pc_ex),
        .val_rn(val1_fwd),
        .val_rm(val2_fwd),
        .imm(imm_ex),
        .shift_operand(shift_operand_ex),
        .signed_imm_24(signed_imm_24_ex),
        .s(s_ex && !(wb_en_ex && dest_ex == 4'd15) && (!IRQ_SUPPORT || !freeze_all_stages)),
        .sr(sr_ex),
        .restore_flags(restore_flags_eff),
        .saved_flags(saved_flags_eff),
        .alu_result(alu_result_ex),
        .val2_out(val2_out_ex),
        .mem_wb_addr(mem_wb_addr_ex),
        .branch_addr(branch_addr_exe),
        .status_out(status_flags_exe),
        .status_next(status_flags_next)
    );

    assign ex_rn_wb_en = (mem_r_en_ex || mem_w_en_ex) && mem_wb_ex && (src1_ex != 4'd15);
    wire        ex_wb_en_filtered = wb_en_ex && (dest_ex != 4'd15 || mem_r_en_ex);

    // EX/MEM Pipeline Register
    wire [3:0] dest_mem, sr_val_mem;
    wire [31:0] val_rm_mem, rn_wb_addr_mem;
    wire mem_byte_mem;

    ex_mem_reg ex_mem_reg_inst (
        .clk(clk),
        .rst(rst),
        .freeze(freeze_all_stages),
        .wb_en_in(mem_pc_load ? 1'b0 : ex_wb_en_filtered),
        .mem_r_en_in(mem_pc_load ? 1'b0 : mem_r_en_ex),
        .mem_w_en_in(mem_pc_load ? 1'b0 : mem_w_en_ex),
        .mem_byte_in(mem_byte_ex),
        .rn_wb_en_in(mem_pc_load ? 1'b0 : ex_rn_wb_en),
        .rn_dest_in(src1_ex),
        .rn_wb_addr_in(mem_wb_addr_ex),
        .alu_result_in(alu_result_ex),
        .sr_val_in(sr_ex),
        .dest_in(dest_ex),
        .val_rm_in(val2_fwd),
        .wb_en_out(wb_en_mem),
        .mem_r_en_out(mem_r_en_mem),
        .mem_w_en_out(mem_w_en_mem),
        .mem_byte_out(mem_byte_mem),
        .rn_wb_en_out(rn_wb_en_mem),
        .rn_dest_out(rn_dest_mem),
        .rn_wb_addr_out(rn_wb_addr_mem),
        .alu_result_out(alu_result_mem),
        .sr_val_out(sr_val_mem),
        .dest_out(dest_mem),
        .val_rm_out(val_rm_mem)
    );

    //-------------------------------------------------------------------------
    // 4. Memory (MEM) Stage: Legacy SRAM or 32-bit SoC Bus
    //-------------------------------------------------------------------------
    wire [31:0] sram_rdata_mem;

    generate
        if (SOC_BUS == 0) begin : gen_legacy_sram
            sram_controller #(.BYTE_ADDRESSING(ARM_COMPATIBLE)) sram_ctrl (
                .clk(clk),
                .rst(rst),
                .cpu_addr(alu_result_mem),
                .cpu_wdata(val_rm_mem),
                .cpu_mem_read(mem_r_en_mem),
                .cpu_mem_write(mem_w_en_mem),
                .cpu_rdata(sram_rdata_mem),
                .cpu_ready(sram_ready),
                .sram_addr(sram_addr),
                .sram_data(sram_data),
                .sram_cs_n(sram_cs_n),
                .sram_oe_n(sram_oe_n),
                .sram_we_n(sram_we_n)
            );
            assign mem_addr  = 32'd0;
            assign mem_wdata = 32'd0;
            assign mem_wstrb = 4'd0;
            assign mem_read  = 1'b0;
            assign mem_write = 1'b0;
        end else begin : gen_soc_bus
            assign sram_ready     = 1'b1;
            assign sram_rdata_mem = 32'd0;
            assign sram_addr      = 11'd0;
            assign sram_data      = 8'bz;
            assign sram_cs_n      = 1'b1;
            assign sram_oe_n      = 1'b1;
            assign sram_we_n      = 1'b1;

            wire ldm_mem_rd = (ldm_state == LDM_STEP) &&  ldm_inst[20];
            wire ldm_mem_wr = (ldm_state == LDM_STEP) && !ldm_inst[20];
            wire [31:0] stm_wdata = (ldm_cur_reg == 4'd15) ? ((pc_id << 2) + 32'd4) : rf_reg3;

            assign mem_addr  = (ldm_state == LDM_STEP) ? ldm_cur_addr : alu_result_mem;
            assign mem_read  = (ldm_state == LDM_STEP) ? ldm_mem_rd : mem_r_en_mem;
            assign mem_write = (ldm_state == LDM_STEP) ? ldm_mem_wr : mem_w_en_mem;
            assign mem_wdata = (ldm_state == LDM_STEP) ? stm_wdata :
                               (mem_byte_mem ? {4{val_rm_mem[7:0]}} : val_rm_mem);
            assign mem_wstrb = !mem_write ? 4'b0000 :
                               ((ldm_state == LDM_IDLE) && mem_byte_mem) ? (4'b0001 << mem_addr[1:0]) :
                               4'b1111;
        end
    endgenerate

    wire [7:0] soc_byte_lane = (mem_addr[1:0] == 2'd0) ? mem_rdata[7:0]   :
                               (mem_addr[1:0] == 2'd1) ? mem_rdata[15:8]  :
                               (mem_addr[1:0] == 2'd2) ? mem_rdata[23:16] :
                                                         mem_rdata[31:24];
    wire [31:0] soc_rdata_formatted = (ldm_state == LDM_IDLE && mem_byte_mem) ?
                                      {24'd0, soc_byte_lane} : mem_rdata;

    assign mem_rdata_eff = SOC_BUS ? soc_rdata_formatted : sram_rdata_mem;
    assign mem_pc_load   = SOC_BUS && mem_r_en_mem && (dest_mem == 4'd15) && bus_ready;

    // MEM/WB Pipeline Register
    wire mem_r_en_wb;
    wire [31:0] alu_result_wb, mem_read_val_wb;

    mem_wb_reg mem_wb_reg_inst (
        .clk(clk),
        .rst(rst),
        .freeze(freeze_all_stages),
        .wb_en_in(mem_pc_load ? 1'b0 : wb_en_mem),
        .mem_r_en_in(mem_pc_load ? 1'b0 : mem_r_en_mem),
        .rn_wb_en_in(rn_wb_en_mem),
        .rn_dest_in(rn_dest_mem),
        .rn_wb_addr_in(rn_wb_addr_mem),
        .alu_result_in(alu_result_mem),
        .mem_read_val_in(mem_rdata_eff),
        .dest_in(dest_mem),
        .wb_en_out(wb_en_mem_wb),
        .mem_r_en_out(mem_r_en_wb),
        .rn_wb_en_out(rn_wb_en_wb),
        .rn_dest_out(rn_dest_wb),
        .rn_wb_addr_out(rn_wb_addr_wb),
        .alu_result_out(alu_result_wb),
        .mem_read_val_out(mem_read_val_wb),
        .dest_out(dest_mem_wb)
    );

    //-------------------------------------------------------------------------
    // 5. Write-Back (WB) Stage
    //-------------------------------------------------------------------------
    mux2to1 #(32) wb_mux (
        .inA(alu_result_wb),
        .inB(mem_read_val_wb),
        .sel(mem_r_en_wb),
        .out(wb_result_mux)
    );

    //-------------------------------------------------------------------------
    // 6. Hazard Detection & Forwarding Units
    //-------------------------------------------------------------------------
    hazard_unit hazard_unit_inst (
        .src1(instruction_id[19:16]),
        .src2(src2_id),
        .two_src(two_src_id),
        .exe_wb_en(wb_en_ex),
        .exe_dest(dest_ex),
        .mem_wb_en(wb_en_mem),
        .mem_dest(dest_mem),
        .exe_mem_r_en(mem_r_en_ex),
        .forwarding_en(forwarding_en),
        .hazard_detected(hazard_detected)
    );

    forwarding_unit forwarding_unit_inst (
        .forwarding_en(forwarding_en),
        .src1(src1_ex),
        .src2(src2_ex),
        .wb_en_mem(wb_en_mem),
        .dest_mem(dest_mem),
        .wb_en_wb(wb_en_mem_wb),
        .dest_wb(dest_mem_wb),
        .sel_src1(sel_fwd_src1),
        .sel_src2(sel_fwd_src2)
    );
endmodule
