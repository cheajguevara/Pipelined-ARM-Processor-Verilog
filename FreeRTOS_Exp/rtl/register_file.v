//=============================================================================
// File Name:    register_file.v
// Design:       5-Stage Pipelined ARM Processor (ARMv4T)
// Description:  Banked ARMv4T Register File (USR/SYS, IRQ, SVC) with dual write ports.
//=============================================================================
`timescale 1ns / 1ps

module register_file (
    input  wire        clk,
    input  wire        rst,
    input  wire [3:0]  src1,
    input  wire [3:0]  src2,
    input  wire [3:0]  src3,
    input  wire [3:0]  dest_wb,
    input  wire [31:0] result_wb,
    input  wire        write_back_en,
    input  wire        wb2_en,
    input  wire [3:0]  wb2_dest,
    input  wire [31:0] wb2_data,
    input  wire [4:0]  cpsr_mode,
    input  wire        rf_force_user,
    input  wire        irq_mode,
    input  wire        irq_save_lr,
    input  wire [31:0] irq_return_addr,
    input  wire        svc_save_lr,
    input  wire [31:0] svc_return_addr,
    input  wire [31:0] pc_plus_8,
    output wire [31:0] reg1,
    output wire [31:0] reg2,
    output wire [31:0] reg3,
    output wire [31:0] irq_lr,
    output wire [31:0] svc_lr
);
    localparam MODE_USR = 5'b10000;
    localparam MODE_IRQ = 5'b10010;
    localparam MODE_SVC = 5'b10011;
    localparam MODE_SYS = 5'b11111;

    reg [31:0] rf [14:0];
    reg [31:0] irq_sp, irq_lr_reg;
    reg [31:0] svc_sp, svc_lr_reg;
    integer i;

    wire is_irq = irq_mode || (cpsr_mode == MODE_IRQ);
    wire is_svc = !irq_mode && (cpsr_mode == MODE_SVC);
    wire is_irq_u = !rf_force_user && is_irq;
    wire is_svc_u = !rf_force_user && is_svc;

    function [31:0] read_reg;
        input [3:0] idx;
        begin
            if (idx == 4'd15)
                read_reg = pc_plus_8;
            else if (is_irq && idx == 4'd13)
                read_reg = irq_sp;
            else if (is_irq && idx == 4'd14)
                read_reg = irq_lr_reg;
            else if (is_svc && idx == 4'd13)
                read_reg = svc_sp;
            else if (is_svc && idx == 4'd14)
                read_reg = svc_lr_reg;
            else
                read_reg = rf[idx];
        end
    endfunction

    function [31:0] read_reg_user;
        input [3:0] idx;
        begin
            if (idx == 4'd15)
                read_reg_user = pc_plus_8;
            else if (is_irq_u && idx == 4'd13)
                read_reg_user = irq_sp;
            else if (is_irq_u && idx == 4'd14)
                read_reg_user = irq_lr_reg;
            else if (is_svc_u && idx == 4'd13)
                read_reg_user = svc_sp;
            else if (is_svc_u && idx == 4'd14)
                read_reg_user = svc_lr_reg;
            else
                read_reg_user = rf[idx];
        end
    endfunction

    assign reg1   = read_reg(src1);
    assign reg2   = read_reg(src2);
    assign reg3   = read_reg_user(src3);
    assign irq_lr = irq_lr_reg;
    assign svc_lr = svc_lr_reg;

    task write_reg;
        input [3:0]  idx;
        input [31:0] val;
        input        use_user;
        reg u_irq, u_svc;
        begin
            u_irq = !use_user && is_irq;
            u_svc = !use_user && is_svc;
            if (idx != 4'd15) begin
                if (u_irq && idx == 4'd13)
                    irq_sp <= val;
                else if (u_irq && idx == 4'd14)
                    irq_lr_reg <= val;
                else if (u_svc && idx == 4'd13)
                    svc_sp <= val;
                else if (u_svc && idx == 4'd14)
                    svc_lr_reg <= val;
                else
                    rf[idx] <= val;
            end
        end
    endtask

    always @(negedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < 15; i = i + 1)
                rf[i] <= 32'd0;
            irq_sp     <= 32'd0;
            irq_lr_reg <= 32'd0;
            svc_sp     <= 32'd0;
            svc_lr_reg <= 32'd0;
        end else begin
            if (write_back_en)
                write_reg(dest_wb, result_wb, 1'b0);
            if (wb2_en)
                write_reg(wb2_dest, wb2_data, rf_force_user);
            if (irq_save_lr)
                irq_lr_reg <= irq_return_addr;
            if (svc_save_lr)
                svc_lr_reg <= svc_return_addr;
        end
    end
endmodule
