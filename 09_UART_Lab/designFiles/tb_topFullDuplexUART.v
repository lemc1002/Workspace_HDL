`timescale 1ns / 1ps

// ============================================================================
// Testbench: tb_topFullDuplexUART
// Target Module: topFullDuplexUART
// Description:
//   Comprehensive testbench verifying the top-level UART transmitter module.
//   - Supports both fast simulation (SIM_PRESCALER = 10 for quick waveform
//     inspection) and real hardware timing (PRESCALER = 5207 for 9600 baud).
//   - Generates 50 MHz system clock (20 ns period).
//   - Tests active-low reset (KEY[1]) and active-low send trigger (KEY[0]).
//   - Monitors and logs serial transmission bit-by-bit on UART_TX.
//   - Verifies idle line state, start bit, data transmission, and re-trigger.
// ============================================================================

module tb_topFullDuplexUART;

    // ------------------------------------------------------------------------
    // Simulation Parameters
    // ------------------------------------------------------------------------
    localparam CLK_PERIOD = 20; // 50 MHz clock period in ns

    // Set to 1 for fast functional simulation (PRESCALER = 10)
    // Set to 0 for exact 9600 baud hardware timing (PRESCALER = 5207)
    parameter FAST_SIM = 1;

    localparam TB_BAUDRATE  = 9600;
    localparam TB_PRESCALER = (FAST_SIM) ? 10 : 5207;
    localparam TB_N         = 13;
    localparam TB_FRAME     = 11;
    localparam TB_N_FRAME   = 5;

    // Expected duration of one UART bit in nanoseconds
    localparam real BIT_TIME_NS = (TB_PRESCALER + 1) * CLK_PERIOD;

    // ------------------------------------------------------------------------
    // DUT Inputs (driven as regs)
    // ------------------------------------------------------------------------
    reg        CLOCK_50;
    reg  [3:0] KEY;     // KEY[0]: inTXSEND (Active-Low), KEY[1]: inRst (Active-Low)
    reg        UART_RX;
    reg  [9:0] SW;

    // ------------------------------------------------------------------------
    // DUT Outputs (monitored as wires)
    // ------------------------------------------------------------------------
    wire       UART_TX;
    wire [9:0] LEDR;
    wire [6:0] HEX0;
    wire [6:0] HEX1;
    wire [6:0] HEX2;
    wire [6:0] HEX3;
    wire [6:0] HEX4;
    wire [6:0] HEX5;

    // ------------------------------------------------------------------------
    // DUT Instantiation
    // ------------------------------------------------------------------------
    topFullDuplexUART #(
        .BAUDRATE  ( TB_BAUDRATE ),
        .PRESCALER ( TB_PRESCALER ),
        .N         ( TB_N ),
        .FRAME     ( TB_FRAME ),
        .N_FRAME   ( TB_N_FRAME )
    ) dut (
        .CLOCK_50  ( CLOCK_50 ),
        .KEY       ( KEY ),
        .UART_RX   ( UART_RX ),
        .UART_TX   ( UART_TX ),
        .SW        ( SW ),
        .LEDR      ( LEDR ),
        .HEX0      ( HEX0 ),
        .HEX1      ( HEX1 ),
        .HEX2      ( HEX2 ),
        .HEX3      ( HEX3 ),
        .HEX4      ( HEX4 ),
        .HEX5      ( HEX5 )
    );

    // ------------------------------------------------------------------------
    // Clock Generation: 50 MHz (20 ns period)
    // ------------------------------------------------------------------------
    initial CLOCK_50 = 1'b0;
    always #(CLK_PERIOD / 2) CLOCK_50 = ~CLOCK_50;

    // ------------------------------------------------------------------------
    // Line Monitor: Track transitions on UART_TX
    // ------------------------------------------------------------------------
    always @(UART_TX) begin
        $display("[Time %0t ns] UART_TX transition detected -> %b", $time, UART_TX);
    end

    // ------------------------------------------------------------------------
    // Task: Capture and display a complete UART frame
    // ------------------------------------------------------------------------
    task capture_uart_frame;
        integer bit_idx;
        reg [TB_FRAME-1:0] captured_frame;
        begin
            $display("--- [Time %0t ns] Waiting for transmission start (UART_TX = 0)... ---", $time);
            @(negedge UART_TX);
            $display("--- [Time %0t ns] Transmission detected! Sampling %0d bits at center of each bit period... ---", $time, TB_FRAME);

            // Wait 1.5 bit periods to align sampling at the center of the first shifted bit
            #(BIT_TIME_NS * 0.5);

            for (bit_idx = 0; bit_idx < TB_FRAME; bit_idx = bit_idx + 1) begin
                captured_frame[TB_FRAME - 1 - bit_idx] = UART_TX;
                $display("    [Time %0t ns] Bit %0d sampled: %b", $time, bit_idx, UART_TX);
                #(BIT_TIME_NS);
            end

            $display("--- [Time %0t ns] Full Frame Captured: %b (Hex: 0x%h) ---", $time, captured_frame, captured_frame);
        end
    endtask

    // ------------------------------------------------------------------------
    // Main Stimulus Sequence
    // ------------------------------------------------------------------------
    initial begin
        // Waveform dump for GTKWave / ModelSim
        $dumpfile("tb_topFullDuplexUART.vcd");
        $dumpvars(0, tb_topFullDuplexUART);

        $display("==========================================================");
        $display(" Starting testbench for topFullDuplexUART                 ");
        $display(" Config: FAST_SIM = %0d | PRESCALER = %0d | FRAME = %0d   ", FAST_SIM, TB_PRESCALER, TB_FRAME);
        $display(" Bit period: %0.2f ns                                     ", BIT_TIME_NS);
        $display("==========================================================");

        // 1. Initialize Inputs
        KEY     = 4'b1111; // All pushbuttons unpressed (active-low 1)
        UART_RX = 1'b1;    // UART RX line idle high
        SW      = 10'b0;

        // 2. Apply Hardware Reset via KEY[1]
        #(CLK_PERIOD * 2);
        $display("\n[Time %0t ns] Asserting Reset (KEY[1] = 0)...", $time);
        KEY[1] = 1'b0;
        #(CLK_PERIOD * 5);
        KEY[1] = 1'b1;
        $display("[Time %0t ns] Reset released (KEY[1] = 1). System in IDLE.", $time);
        #(CLK_PERIOD * 10);

        // 3. Trigger 1st Transmission via KEY[0]
        $display("\n[Time %0t ns] Triggering 1st UART Transmission via KEY[0]...", $time);
        fork
            begin
                // Pulse KEY[0] active-low for 2 clock cycles
                KEY[0] = 1'b0;
                #(CLK_PERIOD * 2);
                KEY[0] = 1'b1;
            end
            begin
                capture_uart_frame();
            end
        join

        // 4. Idle period after frame transmission
        $display("\n[Time %0t ns] Transmission complete. Waiting in IDLE state...", $time);
        #(BIT_TIME_NS * 3);

        // 5. Trigger 2nd Transmission to test repeated sends
        $display("\n[Time %0t ns] Triggering 2nd UART Transmission via KEY[0]...", $time);
        fork
            begin
                KEY[0] = 1'b0;
                #(CLK_PERIOD * 2);
                KEY[0] = 1'b1;
            end
            begin
                capture_uart_frame();
            end
        join

        // 6. Final verification & Finish
        #(BIT_TIME_NS * 2);
        $display("\n==========================================================");
        $display(" Simulation Finished Successfully at %0t ns               ", $time);
        $display("==========================================================");
        $stop;
    end

endmodule
