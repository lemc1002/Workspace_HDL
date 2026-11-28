module DigitalPowerAccumulator #(
    parameter NUM_BITS     = 12,
    parameter OUT_BITS     = 24,
    parameter TRUNC        = 4,
    parameter NUM_DISP     = 5,
// UART TX Parameters (40 MHz clock domain)
    parameter BAUDRATE     = 115200,
    parameter PRESCALER    = 346,       // 40_000_000 / 115_200 - 1 = 346.22 -> 115,274 bps
    parameter N_PRESCALER  = 13,        // ceil(log2(347)) = 13 bits
    parameter DATA_FRAME   = 4'd10,     // 1 start + 8 data + 1 stop
    parameter N_DATA_FRAME = 4'd4,
    parameter DATA_WIDTH   = 8'h8,
    parameter PARITY_EN    = 1'b0,      // 1 = include parity bit, 0 = skip parity
    parameter ODD_PARITY   = 1'b0       // 0 = even parity, 1 = odd parity
) (
    //--------------------------------------------------------------------
    // DE10 REGULAR PINS
    //--------------------------------------------------------------------
    input         CLOCK_50,
    input  [3:0]  KEY,                  // Active-low: KEY[0]=Send 3-byte UART, KEY[1]=Reset
    input  [9:0]  SW,                   // SW[3:0]=ALU Op, SW[9]=ALU Enable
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
    output        ADC_SCLK,

    //--------------------------------------------------------------------
    // UART TX PIN
    //--------------------------------------------------------------------
    output        UART_TX
);

//********************************************************************
//                    Internal signals section
//********************************************************************
// Clock & Reset (40 MHz domain)
wire                        clk_40m;
wire                        pll_locked;
wire                        nRst_40m;
wire                        wEnable = 1'b1;
wire [3:0]                  woQ_Btn;

// ADC & ALU Datapath
wire [11:0]                 adc_ch0;
wire [11:0]                 adc_ch1;
wire                        adc_valid;

wire [OUT_BITS-1:0]         alu_out;
wire                        alu_cout;
wire                        alu_ovf;
wire                        alu_neg;
wire                        alu_zero;
wire                        alu_valid;

// 7-Segment Display
wire [NUM_DISP*4-1:0]       wvBCD;
wire [6:0]                  wvHex0;
wire [6:0]                  wvHex1;
wire [6:0]                  wvHex2;
wire [6:0]                  wvHex3;
wire [6:0]                  wvHex4;

// UART TX & Packet Sequencer Signals (40 MHz domain)
wire [7:0]                  wvTxByte;
wire                        wAutoTxTrigger;
wire                        wTxBusy;
wire [N_DATA_FRAME-1:0]     wvCntTx;
wire                        wTickTx;
wire                        wRstCntTx;
wire                        wEnCntTx;
wire                        wSerialShift;
wire                        wLoadParallel;
wire [DATA_FRAME-1:0]       wvParallelData;

//********************************************************************
//                    Continuous Assignment
//********************************************************************
assign nRst_40m = KEY[1] & pll_locked;
// KEY[1] is active-low (1 when released, 0 when pressed)
// mdebouncer outputs active-high (0 when released, 1 when pressed)

assign HEX0 = wvHex0;
assign HEX1 = wvHex1;
assign HEX2 = wvHex2;
assign HEX3 = wvHex3;
assign HEX4 = wvHex4;
assign HEX5 = 7'b111_1111;      // Unused (active-low off)

assign LEDR[3:0] = {alu_zero, alu_neg, alu_ovf, alu_cout};
assign LEDR[4]   = 1'b0;
assign LEDR[5]   = SW[7];       // Debug mode status (1 = dummy P = 1 mW)
assign LEDR[6]   = SW[8];       // Continuous UART streaming status
assign LEDR[7]   = wTxBusy;     // Indicates active UART transmission
assign LEDR[8]   = SW[9];       // ALU Enable status
assign LEDR[9]   = pll_locked;  // 40 MHz PLL lock status

//********************************************************************
//                    Module instantiation section
//********************************************************************
// 1. 40 MHz PLL
pll_40mhz u_pll_40mhz (
    .refclk   (CLOCK_50),
    .rst      (~KEY[1]),
    .outclk_0 (clk_40m),
    .locked   (pll_locked)
);

// 2. Pushbutton Debouncer (40 MHz domain)
mdebouncer #(
    .BTNS (4)
) u_mdebouncer (
    .iClk    (CLOCK_50),
    .inRst   (KEY[1]),
    .iEnable (wEnable),
    .iBtnA   (KEY[3:0]),
    .oQ_Btn  (woQ_Btn)
);

// 3. Dual-Channel LTC2308 ADC Reader (40 MHz domain)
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

// 4. Registered ALU & Fixed-Point Power Calculator (40 MHz domain)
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

// 5. Binary-to-BCD & 7-Segment Displays
bin2bcd #(
    .NUM_DIGITS (NUM_DISP),
    .NUM_BITS   (17)
) mAritmetic (
    .ivBinary (alu_out[16:0]),
    .ovBCD    (wvBCD)
);
//bin2bcd #(
//    .NUM_DIGITS (NUM_DISP),
//    .NUM_BITS   (17)
//) mAritmetic (
//    .ivBinary ({5'd0, adc_ch0}),
//    .ovBCD    (wvBCD)
//);

m7SegDisp m7segU  (.ivSeg(wvBCD[3:0]),   .ov7Seg(wvHex0));
m7SegDisp m7segD  (.ivSeg(wvBCD[7:4]),   .ov7Seg(wvHex1));
m7SegDisp m7segH  (.ivSeg(wvBCD[11:8]),  .ov7Seg(wvHex2));
m7SegDisp m7segT  (.ivSeg(wvBCD[15:12]), .ov7Seg(wvHex3));
m7SegDisp m7segTT (.ivSeg(wvBCD[19:16]), .ov7Seg(wvHex4));

//// 6. 3-Byte UART Packet Sequencer (40 MHz domain)
//mUartPktSequencer u_mUartPktSequencer (
//    .iClk         (clk_40m),
//    .inRst        (nRst_40m),
//    .iEnable      (wEnable),
//    .inSendBtn    (woQ_Btn[0]),
//    .ivData24     (alu_out),
//    .iTxBusy      (wTxBusy),
//    .ovTxByte     (wvTxByte),
//    .ornTxTrigger (wAutoTxTrigger)
//);

// Debug Mux: SW[7] = 1 injects dummy Power = 1 mW (17'd1) into the 4-byte packet stream
wire [16:0] wvPowerMux = SW[7] ? 17'd1 : alu_out[16:0];


// 6. 4-Byte Framed UART Packet Sequencer (40 MHz domain)
mUartPktSequencer #(
    .SAMPLE_DIV (16'd50)          // ~1,010 frames/sec at 115200 baud
) u_mUartPktSequencer (
    .iClk         (clk_40m),
    .inRst        (nRst_40m),
    .iEnable      (wEnable),
    .iAutoStream  (SW[8]),        // SW[8]=1: Continuous scope stream; SW[8]=0: KEY[0] single-shot
    .iDataValid   (alu_valid),
    .inSendBtn    (woQ_Btn[0]),
    .ivPower17    (wvPowerMux),   // Sends 17'd1 when SW[7]=1, live ALU power when SW[7]=0
    .iTxBusy      (wTxBusy),
    .ovTxByte     (wvTxByte),
    .ornTxTrigger (wAutoTxTrigger)
);




// 7. UART Transmitter Pipeline (40 MHz domain)
mFSM_TxUART #(
    .DATA_FRAME (DATA_FRAME),
    .DATA_WIDTH (DATA_WIDTH),
    .PARITY_EN  (PARITY_EN)
) u_mFSM_UART_Tx (
    .iClk           (clk_40m),
    .inRst          (nRst_40m),
    .iEnable        (wEnable),
    .iHit           (wTickTx),
    .inTXSEND       (wAutoTxTrigger),
    .iShiftCount    (wvCntTx[N_DATA_FRAME-1:0]),
    .orSerialShift  (wSerialShift),
    .orLoadParallel (wLoadParallel),
    .orEnCnt        (wEnCntTx),
    .ornRstCnt      (wRstCntTx),
    .oBusy          (wTxBusy)
);

mDataFrameGenerator #(
    .DATA_FRAME (DATA_FRAME),
    .DATA_WIDTH (DATA_WIDTH),
    .PARITY_EN  (PARITY_EN),
    .ODD_PARITY (ODD_PARITY)
) u_mDataFrameGenerator (
    .iClk           (clk_40m),
    .inRst          (nRst_40m),
    .iEnable        (wEnable),
    .iLoad          (wLoadParallel),
    .irvDataFrame   (wvTxByte),
    .ovParallelData (wvParallelData)
);

mShiftReg #(
    .SHREG_SIZE (DATA_FRAME)
) u_mShiftReg_Tx (
    .iClk            (clk_40m),
    .inRst           (nRst_40m),
    .iSerialShift    (wSerialShift),
    .iParallelLoad   (wLoadParallel),
    .iSerialDataIn   (1'b1),
    .iParallelDataIn (wvParallelData),
    .oSQ             (UART_TX),
    .oPQ             ()
);

mUnitCounter #(
    .CNT_SIZE (N_PRESCALER),
    .MAX_CNT  (PRESCALER)
) u_mPrescaler_ins (
    .iClk       (clk_40m),
    .inRst      (nRst_40m),
    .iEnable    (wEnCntTx),
    .iUpDown    (1'b1),
    .iLoadMode  (1'b0),
    .ivLoadData ({N_PRESCALER{1'b0}}),
    .ovCnt      (),
    .oMaxHit    (wTickTx)
);

mUnitCounter #(
    .CNT_SIZE (N_DATA_FRAME),
    .MAX_CNT  (DATA_FRAME)
) u_mFrame_cnt_TX (
    .iClk       (clk_40m),
    .inRst      (wRstCntTx),
    .iEnable    (wTickTx),
    .iUpDown    (1'b1),
    .iLoadMode  (1'b0),
    .ivLoadData ({N_DATA_FRAME{1'b0}}),
    .ovCnt      (wvCntTx),
    .oMaxHit    ()
);

endmodule