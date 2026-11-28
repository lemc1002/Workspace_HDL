module mAdcLtc2308 #(
    parameter DATA_BITS_NUM      = 12,
    parameter CMD_BITS_NUM       = 6,
    parameter CH_NUM             = 8,
    parameter tWHCONV            = 3,   // CONVST High Time, min 20 ns
    parameter tCONV              = 64,  // 1.6 us max @ 40 MHz = 64 cycles
    parameter tHCONVST           = 320  // 320 for 100 kHz; set to 12 for 500 kHz
) (
    input                          clk, // 40MHz = 25ns
    input                          measure_start,
    input      [2:0]               measure_ch,
    output reg                     measure_done,
    output     [DATA_BITS_NUM-1:0] measure_dataread,
    output                         ADC_CONVST,
    output                         ADC_SCK,
    output reg                     ADC_SDI,
    input                          ADC_SDO
);

localparam tCONVST_HIGH_START = 0;
localparam tCONVST_HIGH_END   = tCONVST_HIGH_START + tWHCONV;

localparam tCLK_START         = tCONVST_HIGH_START + tCONV;
localparam tCLK_END           = tCLK_START + DATA_BITS_NUM;

localparam tCONFIG_START      = tCONVST_HIGH_END;
localparam tCONFIG_END        = tCLK_START + CMD_BITS_NUM - 1;

localparam tDONE              = tCLK_END + tHCONVST;

localparam UNI_MODE           = 1'b1; // 1: Unipolar, 0: Bipolar
localparam SLP_MODE           = 1'b0; // 1: Enable sleep

// Synchronous rising-edge detector on measure_start (no async glitch net)
reg pre_measure_start;
always @(posedge clk) begin
    pre_measure_start <= measure_start;
end

wire start_pulse = (~pre_measure_start) & measure_start;

// Tick counter
reg [15:0] tick;
always @(posedge clk) begin
    if (start_pulse)
        tick <= 16'd0;
    else if (tick < tDONE)
        tick <= tick + 16'd1;
end

// ADC_CONVST
assign ADC_CONVST = (tick >= tCONVST_HIGH_START && tick < tCONVST_HIGH_END) ? 1'b1 : 1'b0;

// ADC_SCK (gated on negedge clk to avoid glitches)
reg clk_enable;
always @(negedge clk) begin
    if (start_pulse)
        clk_enable <= 1'b0;
    else if (tick >= tCLK_START && tick < tCLK_END)
        clk_enable <= 1'b1;
    else
        clk_enable <= 1'b0;
end

assign ADC_SCK = clk_enable ? clk : 1'b0;

// Read data on negedge clk
reg [(DATA_BITS_NUM-1):0] read_data;
reg [3:0] write_pos;

assign measure_dataread = read_data;

always @(negedge clk) begin
    if (start_pulse) begin
        read_data <= {DATA_BITS_NUM{1'b0}};
        write_pos <= DATA_BITS_NUM - 1;
    end else if (clk_enable) begin
        read_data[write_pos] <= ADC_SDO;
        write_pos <= write_pos - 1'b1;
    end
end

// Measure done
wire read_ch_done = (tick == tDONE);

always @(posedge clk) begin
    if (start_pulse)
        measure_done <= 1'b0;
    else if (read_ch_done)
        measure_done <= 1'b1;
end

// Synchronous channel config latch (replaces async @(negedge reset_n) latch)
reg [(CMD_BITS_NUM-1):0] config_cmd;

always @(posedge clk) begin
    if (start_pulse) begin
        case (measure_ch)
            3'd0 : config_cmd <= {4'h8, UNI_MODE, SLP_MODE};
            3'd1 : config_cmd <= {4'hC, UNI_MODE, SLP_MODE};
            3'd2 : config_cmd <= {4'h9, UNI_MODE, SLP_MODE};
            3'd3 : config_cmd <= {4'hD, UNI_MODE, SLP_MODE};
            3'd4 : config_cmd <= {4'hA, UNI_MODE, SLP_MODE};
            3'd5 : config_cmd <= {4'hE, UNI_MODE, SLP_MODE};
            3'd6 : config_cmd <= {4'hB, UNI_MODE, SLP_MODE};
            3'd7 : config_cmd <= {4'hF, UNI_MODE, SLP_MODE};
            default : config_cmd <= {4'hF, 2'b00};
        endcase
    end
end

// Serial config command to ADC chip
wire config_init   = (tick == tCONFIG_START);
wire config_enable = (tick > tCLK_START && tick <= tCONFIG_END);
wire config_done   = (tick > tCONFIG_END);
reg [2:0] sdi_index;

always @(negedge clk) begin
    if (config_init) begin
        ADC_SDI   <= config_cmd[CMD_BITS_NUM-1];
        sdi_index <= CMD_BITS_NUM - 2;
    end else if (config_enable) begin
        ADC_SDI   <= config_cmd[sdi_index];
        sdi_index <= sdi_index - 1'b1;
    end else if (config_done) begin
        ADC_SDI <= 1'b0;
    end
end

endmodule