module adc_reader (
    input  wire        iClk,        // 40 MHz from PLL (or 50 MHz if parameters scaled)
    input  wire        nRst,      // Active-low reset (KEY[0])
    output reg  [11:0] ch0_data,   // Stable 12-bit reading from CH0
    output reg  [11:0] ch1_data,   // Stable 12-bit reading from CH1
    output reg         data_valid, // 1-clk pulse when both CH0 and CH1 have updated

    // Physical LTC2308 SPI Pins
    output wire        ADC_CONVST,
    output wire        ADC_SCLK,
    output wire        ADC_DIN,
    input  wire        ADC_DOUT
);

    reg        measure_start;
    reg  [2:0] measure_ch;
    wire       measure_done;
    wire [11:0] measure_dataread;

    // Instantiate Terasic's mAdcLtc2308 module
    // (If using CLOCK_50 directly without a 40 MHz PLL, override:
    //  .tWHCONV(4), .tCONV(80), .tHCONVST(400) )
	mAdcLtc2308 #(
		 .DATA_BITS_NUM (12),
		 .CMD_BITS_NUM  (6),
		 .CH_NUM        (8),
		 .tWHCONV       (3),      // CONVST high time (min 20 ns)
		 .tCONV         (64),     // 1.6 us max @ 40 MHz
		 .tHCONVST      (320)     // 320 = 100 kHz sample rate; 12 = 500 kHz sample rate
	) u_adc_ltc2308 (
		 .clk              (iClk),      // 40 MHz clock input
		 .measure_start    (measure_start),
		 .measure_ch       (measure_ch),
		 .measure_done     (measure_done),
		 .measure_dataread (measure_dataread),

		 // Physical DE10-Standard Top-Level ADC Pins
		 .ADC_CONVST       (ADC_CONVST),
		 .ADC_SCK          (ADC_SCLK),     // Note: Module port is ADC_SCK; top-level pin is ADC_SCLK
		 .ADC_SDI          (ADC_DIN),      // Note: Module port is ADC_SDI; top-level pin is ADC_DIN
		 .ADC_SDO          (ADC_DOUT)      // Note: Module port is ADC_SDO; top-level pin is ADC_DOUT
	);

    // Sequencer FSM states
    localparam [1:0] S_START_PULSE = 2'd0,
                     S_WAIT_BUSY   = 2'd1,
                     S_WAIT_DONE   = 2'd2,
                     S_CAPTURE     = 2'd3;

    reg [1:0] state;

    always @(posedge iClk or negedge nRst) begin
        if (!nRst) begin
            state         <= S_START_PULSE;
            measure_start <= 1'b0;
            measure_ch    <= 3'd0;
            ch0_data      <= 12'd0;
            ch1_data      <= 12'd0;
            data_valid    <= 1'b0;
        end else begin
            data_valid <= 1'b0;

            case (state)
                // 1. Assert measure_start=1 (with measure_ch already stable)
                S_START_PULSE: begin
                    measure_start <= 1'b1;
                    state         <= S_WAIT_BUSY;
                end

                // 2. Drop measure_start=0 so the next rising edge can be detected later
                S_WAIT_BUSY: begin
                    measure_start <= 1'b0;
                    if (!measure_done) begin
                        state <= S_WAIT_DONE;
                    end
                end

                // 3. Wait for mAdcLtc2308 to finish conversion + acquisition
                S_WAIT_DONE: begin
                    if (measure_done) begin
                        state <= S_CAPTURE;
                    end
                end

                // 4. Latch data (remember: result corresponds to the PREVIOUS channel)
                S_CAPTURE: begin
                    if (measure_ch == 3'd1) begin
                        // We just sent CH1 config, so received data is CH0
                        ch0_data   <= measure_dataread;
                        measure_ch <= 3'd0; // Request CH0 next
                    end else begin
                        // We just sent CH0 config, so received data is CH1
                        ch1_data   <= measure_dataread;
                        data_valid <= 1'b1; // Both CH0 and CH1 are now fresh
                        measure_ch <= 3'd1; // Request CH1 next
                    end
                    state <= S_START_PULSE;
                end

                default: state <= S_START_PULSE;
            endcase
        end
    end

endmodule