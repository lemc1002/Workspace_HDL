module mALUlogic #(
    parameter TRUNC    = 4,
    parameter NUM_BITS = 12,
    parameter OUT_BITS = 24
) (
    input  wire                  iClk,        // 40 MHz clock
    input  wire                  nRst,        // Active-low reset
    input  wire                  iEnable,     // Active-high enable (SW[9])
    input  wire                  iValid,      // Connects to adc_reader data_valid
    input  wire [NUM_BITS-1:0]   ivDataA,     // CH0: Voltage in mV (0..4095)
    input  wire [NUM_BITS-1:0]   ivDataB,     // CH1: Shunt voltage in mV (0..4095)
    input  wire [3:0]            ivSel,
    output reg  [OUT_BITS-1:0]   ovMuxOut,    // 24-bit result
    output reg                   oCout,
    output reg                   oOvf,
    output reg                   oNegative,
    output reg                   oZero,
    output reg                   oValid
);

//********************************************************************
//                    Fixed-Point Shunt Constant (R_SHUNT = 0.220 Ohm)
//********************************************************************
    // 1 / 0.220 = 4.54545... -> In Q12 fixed-point: round(4096 / 0.220) = 18618
    localparam [15:0] INV_R_SHUNT_Q12 = 16'd18618;

//********************************************************************
//                    Internal signals section
//********************************************************************
    reg  [NUM_BITS-1:0] rDataA;
    reg  [NUM_BITS-1:0] rDataB;
    reg  [3:0]          rSel;
    reg                 rValid;

    wire [OUT_BITS-1:0] wvMuxOut;
    wire [NUM_BITS-1:0] wvSumSubOut;
    wire                wCout;
    wire                wOvf;
    wire                wZero;
    wire                wNegative;

    // Scaled Current (mA) and Instantaneous Power (mW) datapath
    wire [27:0]         wCurrMult;
    wire [15:0]         wCurrent_mA;
    wire [27:0]         wPowerMult;
    wire [OUT_BITS-1:0] wPower_mW;

    // I (mA) = (rDataB_mV * 18618) >> 12   (Range: 0 .. 18,613 mA)
    assign wCurrMult   = rDataB * INV_R_SHUNT_Q12;
    assign wCurrent_mA = wCurrMult[27:12];

    // P (mW) = (V_mV * I_mA) >> 10         (Range: 0 .. 74,433 mW, ~2.4% scale factor vs /1000)
    // Note: For exact /1000 scaling, use (rDataA * wCurrent_mA * 17'd67109) >> 26
    assign wPowerMult  = rDataA * wCurrent_mA;
    assign wPower_mW   = {6'd0, wPowerMult[27:10]};

//********************************************************************
//                    Sequential logic section
//********************************************************************
    always @(posedge iClk or negedge nRst) begin
        if (!nRst) begin
            rDataA <= {NUM_BITS{1'b0}};
            rDataB <= {NUM_BITS{1'b0}};
            rSel   <= 4'd0;
            rValid <= 1'b0;
        end else if (iEnable) begin
            rValid <= iValid;
            if (iValid) begin
                rDataA <= ivDataA;
                rDataB <= ivDataB;
                rSel   <= ivSel;
            end
        end else begin
            rValid <= 1'b0;
        end
    end

    always @(posedge iClk or negedge nRst) begin
        if (!nRst) begin
            ovMuxOut  <= {OUT_BITS{1'b0}};
            oCout     <= 1'b0;
            oOvf      <= 1'b0;
            oNegative <= 1'b0;
            oZero     <= 1'b0;
            oValid    <= 1'b0;
        end else if (iEnable) begin
            oValid <= rValid;
            if (rValid) begin
                ovMuxOut  <= wvMuxOut;
                oCout     <= wCout;
                oOvf      <= wOvf;
                oNegative <= wNegative;
                oZero     <= wZero;
            end
        end else begin
            oValid <= 1'b0;
        end
    end
//********************************************************************
//                    Module instantiation section
//********************************************************************
    mp_fadder #(
        .NUM_BITS (NUM_BITS)
    ) signedSumSub (
        .ivDataA   (rDataA),
        .ivDataB   (rSel[0] ? (~rDataB) : rDataB),
        .iCin      (rSel[0] ? 1'b1 : 1'b0),
        .ovpSumOut (wvSumSubOut),
        .oCout     (wCout),
        .oOvf      (wOvf),
        .oZero     (wZero),
        .oNeg      (wNegative)
    );

    mux16to1 #(
        .NUM_BITS (OUT_BITS)
    ) mainMux (
        .ivData00 ({{(OUT_BITS-NUM_BITS){1'b0}}, wvSumSubOut}),                  // 0x0: V + Vshunt
        .ivData01 ({{(OUT_BITS-NUM_BITS){1'b0}}, wvSumSubOut}),                  // 0x1: V - Vshunt
        .ivData02 ({{(OUT_BITS-NUM_BITS){1'b0}}, (~rDataB + 12'd1)}),            // 0x2: -Vshunt
        .ivData03 (wPower_mW),                                                   // 0x3: Power P = V * (Vshunt / 0.220) in mW
        .ivData04 ({{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA & rDataB)}),            // 0x4: AND
        .ivData05 ({{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA | rDataB)}),            // 0x5: OR
        .ivData06 ({{(OUT_BITS-NUM_BITS){1'b0}}, (~rDataA)}),                    // 0x6: NOT A
        .ivData07 ({{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA ^ rDataB)}),            // 0x7: XOR
        .ivData08 ({{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA << rDataB)}),           // 0x8: SHL
        .ivData09 ({{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA >> rDataB)}),           // 0x9: SHR
        .ivData0A ({8'd0, wCurrent_mA}),                                         // 0xA: Current I = Vshunt / 0.220 in mA
        .ivData0B ({{(OUT_BITS-NUM_BITS){1'b0}}, rDataA}),                       // 0xB: Raw CH0 Voltage in mV
        .ivData0C ({{(OUT_BITS-NUM_BITS){1'b0}}, rDataB}),                       // 0xC: Raw CH1 Shunt Voltage in mV
        .ivData0D ({OUT_BITS{1'b0}}),
        .ivData0E ({OUT_BITS{1'b0}}),
        .ivData0F ({{(OUT_BITS-1){1'b0}}, 1'b1}),
        .ivSel    (rSel),
        .ovMuxout (wvMuxOut)
    );

endmodule