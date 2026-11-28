module DigitalPowerAccumulator #(
    parameter NUM_BITS = 12,
    parameter OUT_BITS = 24,
    parameter TRUNC    = 4,
    parameter NUM_DISP = 5        // 5 active displays (HEX4..HEX0) for up to 99,999 mW / mA
) (
    //--------------------------------------------------------------------
    // DE10 REGULAR PINS
    //--------------------------------------------------------------------
    input         CLOCK_50,
    input  [3:0]  KEY,            // Active-low pushbuttons: KEY[1]=Reset
    input  [9:0]  SW,             // SW[3:0]=ALU Op, SW[9]=ALU Enable
    output [9:0]  LEDR,
    output [6:0]  HEX0,
    output [6:0]  HEX1,
    output [6:0]  HEX2,
    output [6:0]  HEX3,
    output [6:0]  HEX4,
    output [6:0]  HEX5,

    //--------------------------------------------------------------------
    // ADC PINS
    //--------------------------------------------------------------------
    output        ADC_CONVST,
    output        ADC_DIN,
    input         ADC_DOUT,
    output        ADC_SCLK
);

//********************************************************************
//                    Internal signals section
//********************************************************************
wire                    clk_40m;
wire                    pll_locked;
wire                    nRst_40m;

wire [11:0]             adc_ch0;
wire [11:0]             adc_ch1;
wire                    adc_valid;

wire [OUT_BITS-1:0]     alu_out;        // Widened to 24 bits to match mALUlogic
wire                    alu_cout;
wire                    alu_ovf;
wire                    alu_neg;
wire                    alu_zero;
wire                    alu_valid;

wire [NUM_DISP*4-1:0]   wvBCD;          // 20 bits (5 BCD digits x 4 bits)
wire [6:0]              wvHex0;
wire [6:0]              wvHex1;
wire [6:0]              wvHex2;
wire [6:0]              wvHex3;
wire [6:0]              wvHex4;

wire                    wEnable = 1'b1;
wire [3:0]              woQ_Btn;

//********************************************************************
//                    Continuous Assignment
//********************************************************************
assign nRst_40m = KEY[1] & pll_locked;

assign HEX0 = wvHex0;
assign HEX1 = wvHex1;
assign HEX2 = wvHex2;
assign HEX3 = wvHex3;
assign HEX4 = wvHex4;           // Active for 5-digit readings (up to 74,433 mW / 18,613 mA)
assign HEX5 = 7'b111_1111;      // Unused (active-low off)

assign LEDR[3:0] = {alu_zero, alu_neg, alu_ovf, alu_cout};
assign LEDR[7:4] = 4'b0000;
assign LEDR[8]   = SW[9];       // ALU Enable status
assign LEDR[9]   = pll_locked;  // 40 MHz PLL lock status

//********************************************************************
//                    Module instantiation section
//********************************************************************
pll_40mhz u_pll_40mhz (
    .refclk   (CLOCK_50),
    .rst      (~KEY[1]),
    .outclk_0 (clk_40m),
    .locked   (pll_locked)
);

adc_reader u_adc_reader (
    .iClk       (clk_40m),
    .nRst       (nRst_40m),
    .ch0_data   (adc_ch0),
    .ch1_data   (adc_ch1),
    .data_valid (adc_valid),
    .ADC_CONVST (ADC_CONVST),
    .ADC_SCLK   (ADC_SCLK),
    .ADC_DIN    (ADC_DIN),
    .ADC_DOUT   (ADC_DOUT)
);

mALUlogic #(
    .TRUNC    (TRUNC),
    .NUM_BITS (NUM_BITS),
    .OUT_BITS (OUT_BITS)
) u_alu (
    .iClk      (clk_40m),
    .nRst      (nRst_40m),
    .iEnable   (SW[9]),
    .iValid    (adc_valid),
    .ivDataA   (adc_ch0),
    .ivDataB   (adc_ch1),
    .ivSel     (SW[3:0]),
    .ovMuxOut  (alu_out),
    .oCout     (alu_cout),
    .oOvf      (alu_ovf),
    .oNegative (alu_neg),
    .oZero     (alu_zero),
    .oValid    (alu_valid)
);

mdebouncer #(
    .BTNS (4)
) u_mdebouncer (
    .iClk    (CLOCK_50),
    .inRst   (KEY[1]),
    .iEnable (wEnable),
    .iBtnA   (KEY[3:0]),
    .oQ_Btn  (woQ_Btn)
);

// 17 bits covers up to 131,071 (handles max 74,433 mW and 18,613 mA without overflow)
bin2bcd #(
    .NUM_DIGITS (NUM_DISP),
    .NUM_BITS   (17)
) mAritmetic (
    .ivBinary (alu_out[16:0]),
    .ovBCD    (wvBCD)
);

m7SegDisp m7segU (
    .ivSeg  (wvBCD[3:0]),
    .ov7Seg (wvHex0)
);

m7SegDisp m7segD (
    .ivSeg  (wvBCD[7:4]),
    .ov7Seg (wvHex1)
);

m7SegDisp m7segH (
    .ivSeg  (wvBCD[11:8]),
    .ov7Seg (wvHex2)
);

m7SegDisp m7segT (
    .ivSeg  (wvBCD[15:12]),
    .ov7Seg (wvHex3)
);

m7SegDisp m7segTT (
    .ivSeg  (wvBCD[19:16]),
    .ov7Seg (wvHex4)
);

endmodule