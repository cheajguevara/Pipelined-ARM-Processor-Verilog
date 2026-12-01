//=============================================================================
// File Name:    arm_soc.v
// Design:       ARMv4T SoC (ARM Replacement for RV32I SoC)
// Description:  64 KiB unified instruction/data RAM, 64-bit CLINT-style timer,
//               and 8-N-1 MMIO UART connected to 5-stage pipelined arm_core.
//=============================================================================
`timescale 1ns / 1ps

module arm_soc #(
    parameter INIT_FILE    = "freertos_program.hex",
    parameter MEM_WORDS    = 16384, // 64 KiB
    parameter CLKS_PER_BIT = 16
) (
    input  wire clk,
    input  wire rst,
    output wire uart_tx,
    output wire uart_overrun,
    output wire [31:0] pc_out
);
    //-------------------------------------------------------------------------
    // 1. Unified 64 KiB Instruction/Data Memory
    //-------------------------------------------------------------------------
    reg [31:0] mem [0:MEM_WORDS-1];
    integer i;
    initial begin
        for (i = 0; i < MEM_WORDS; i = i + 1)
            mem[i] = 32'd0;
        if (INIT_FILE != "")
            $readmemb(INIT_FILE, mem);
    end

    wire [31:0] instruction;
    wire [31:0] mem_addr, mem_wdata, mem_rdata;
    wire [3:0]  mem_wstrb;
    wire        mem_read, mem_write;
    wire        irq_active;

    //-------------------------------------------------------------------------
    // 2. Address Decode
    //-------------------------------------------------------------------------
    wire sel_ram   = (mem_addr[31:16] == 16'h0000);
    wire sel_uart  = (mem_addr[31:4]  == 28'h1000_000);
    wire sel_timer = (mem_addr[31:4]  == 28'h2000_000);

    //-------------------------------------------------------------------------
    // 3. 64-bit CLINT-style Timer (0x2000_0000 - 0x2000_000F)
    //-------------------------------------------------------------------------
    reg [63:0] mtime;
    reg [63:0] mtimecmp;
    wire       timer_irq = (mtime >= mtimecmp);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            mtime    <= 64'd0;
            mtimecmp <= 64'hFFFF_FFFF_FFFF_FFFF;
        end else begin
            mtime <= mtime + 64'd1;
            if (mem_write && sel_timer) begin
                case (mem_addr[3:2])
                    2'd0: mtime[31:0]     <= mem_wdata;
                    2'd1: mtime[63:32]    <= mem_wdata;
                    2'd2: mtimecmp[31:0]  <= mem_wdata;
                    2'd3: mtimecmp[63:32] <= mem_wdata;
                endcase
            end
        end
    end

    //-------------------------------------------------------------------------
    // 4. MMIO 8-N-1 UART Transmitter (0x1000_0000)
    //-------------------------------------------------------------------------
    reg [9:0]  uart_shift;
    reg [31:0] uart_clk_cnt;
    reg [3:0]  uart_bit_cnt;
    reg        uart_busy;
    reg        uart_overrun_reg;

    assign uart_tx      = uart_busy ? uart_shift[0] : 1'b1;
    assign uart_overrun = uart_overrun_reg;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            uart_shift       <= 10'h3ff;
            uart_clk_cnt     <= 32'd0;
            uart_bit_cnt     <= 4'd0;
            uart_busy        <= 1'b0;
            uart_overrun_reg <= 1'b0;
        end else begin
            if (uart_busy) begin
                if (uart_clk_cnt == CLKS_PER_BIT - 1) begin
                    uart_clk_cnt <= 32'd0;
                    uart_shift   <= {1'b1, uart_shift[9:1]};
                    if (uart_bit_cnt == 4'd9)
                        uart_busy <= 1'b0;
                    else
                        uart_bit_cnt <= uart_bit_cnt + 4'd1;
                end else begin
                    uart_clk_cnt <= uart_clk_cnt + 32'd1;
                end
            end

            if (mem_write && sel_uart && mem_addr[3:2] == 2'd0) begin
                if (uart_busy) begin
                    uart_overrun_reg <= 1'b1;
                end else begin
                    uart_shift   <= {1'b1, mem_wdata[7:0], 1'b0};
                    uart_clk_cnt <= 32'd0;
                    uart_bit_cnt <= 4'd0;
                    uart_busy    <= 1'b1;
                end
            end
        end
    end

    //-------------------------------------------------------------------------
    // 5. RAM Read / Write & Peripheral Read Mux
    //-------------------------------------------------------------------------
    assign instruction = mem[pc_out[13:0]];

    always @(posedge clk) begin
        if (mem_write && sel_ram) begin
            if (mem_wstrb[0]) mem[mem_addr[15:2]][7:0]   <= mem_wdata[7:0];
            if (mem_wstrb[1]) mem[mem_addr[15:2]][15:8]  <= mem_wdata[15:8];
            if (mem_wstrb[2]) mem[mem_addr[15:2]][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) mem[mem_addr[15:2]][31:24] <= mem_wdata[31:24];
        end
    end

    reg [31:0] timer_rdata;
    always @(*) begin
        case (mem_addr[3:2])
            2'd0: timer_rdata = mtime[31:0];
            2'd1: timer_rdata = mtime[63:32];
            2'd2: timer_rdata = mtimecmp[31:0];
            2'd3: timer_rdata = mtimecmp[63:32];
        endcase
    end

    assign mem_rdata = sel_ram   ? mem[mem_addr[15:2]] :
                       sel_uart  ? {31'd0, !uart_busy} :
                       sel_timer ? timer_rdata :
                                   32'd0;

    //-------------------------------------------------------------------------
    // 6. ARMv4T 5-Stage Pipelined Core
    //-------------------------------------------------------------------------
    arm_core #(
        .ARM_COMPATIBLE(1),
        .IRQ_SUPPORT(1),
        .SOC_BUS(1)
    ) cpu (
        .clk(clk),
        .rst(rst),
        .forwarding_en(1'b1),
        .instruction_in(instruction),
        .pc_out(pc_out),
        .sram_addr(),
        .sram_data(),
        .sram_cs_n(),
        .sram_oe_n(),
        .sram_we_n(),
        .mem_addr(mem_addr),
        .mem_wdata(mem_wdata),
        .mem_wstrb(mem_wstrb),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .mem_rdata(mem_rdata),
        .mem_ready(1'b1),
        .irq(timer_irq),
        .irq_active(irq_active)
    );
endmodule
