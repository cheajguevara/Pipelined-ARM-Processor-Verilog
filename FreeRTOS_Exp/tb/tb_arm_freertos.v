`timescale 1ns / 1ps

module tb_arm_freertos;
    localparam CLKS_PER_BIT = 8;

    reg clk = 0;
    reg rst = 1;
    wire uart_tx, uart_overrun;
    wire [31:0] pc;

    always #5 clk = ~clk;

    arm_soc #(
        .INIT_FILE("freertos_program.hex"),
        .MEM_WORDS(16384),
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) dut (
        .clk(clk),
        .rst(rst),
        .uart_tx(uart_tx),
        .uart_overrun(uart_overrun),
        .pc_out(pc)
    );

    integer line_cnt = 0;
    reg [7:0] rx_byte;

    task receive_byte;
        output [7:0] value;
        integer i;
        begin
            @(negedge uart_tx);
            #(CLKS_PER_BIT * 5);
            if (uart_tx !== 1'b0)
                $fatal(1, "Invalid UART start bit");
            for (i = 0; i < 8; i = i + 1) begin
                #(CLKS_PER_BIT * 10);
                value[i] = uart_tx;
            end
            #(CLKS_PER_BIT * 10);
            if (uart_tx !== 1'b1)
                $fatal(1, "Invalid UART stop bit");
        end
    endtask

    initial begin
        #31 rst = 0;
        $display("[TB] Released reset. Waiting for FreeRTOS UART output...");
        while (line_cnt < 5) begin
            receive_byte(rx_byte);
            $write("%c", rx_byte);
            if (rx_byte == 8'h0a)
                line_cnt = line_cnt + 1;
        end
        if (uart_overrun)
            $fatal(1, "UART overrun occurred");
        $display("[TB] PASS: FreeRTOS booted and printed %0d UART lines!", line_cnt);
        $finish;
    end

    initial begin
        #5000000;
        $fatal(1, "Simulation timed out at PC = %08x (byte 0x%08x)", pc, pc << 2);
    end
endmodule
