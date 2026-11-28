module mALUlogic #(
    parameter TRUNC    = 4,
    parameter NUM_BITS = 12,
    parameter OUT_BITS = 24
) (
    input  wire                  iClk,        // 40 MHz clock
    input  wire                  nRst,        // Active-low reset
    input  wire                  iEnable,     // Active-high enable (SW[9])
    input  wire                  iValid,      // Connects to adc_reader data_valid
    input  wire [NUM_BITS-1:0]   ivDataA,     // CH0: Bus Voltage in mV (0..4095)
    input  wire [NUM_BITS-1:0]   ivDataB,     // CH1: Shunt Voltage in mV (0..4095)
    input  wire [3:0]            ivSel,
    output reg  [OUT_BITS-1:0]   ovMuxOut,    // 24-bit result
    output reg                   oCout,
    output reg                   oOvf,
    output reg                   oNegative,
    output reg                   oZero,
    output reg                   oValid
);

//********************************************************************
//                    Internal signals section
//********************************************************************
    reg  [NUM_BITS-1:0] rDataA;
    reg  [NUM_BITS-1:0] rDataB;
    reg  [3:0]          rSel;
    reg                 rValid;

    reg  [OUT_BITS-1:0] wvMuxOut;
    wire [NUM_BITS-1:0] wvSumSubOut;
    wire                wCout;
    wire                wOvf;
    wire                wZero;
    wire                wNegative;

    // Scaled Current (mA) and Instantaneous Power (mW) for R_SHUNT = 1.000 Ohm
    wire [15:0]         wCurrent_mA;
    wire [40:0]         wPowerExact;
    wire [OUT_BITS-1:0] wPower_mW;

    // R_SHUNT = 1.000 Ohm -> I (mA) = V_shunt (mV) / 1.0 = rDataB directly (0 .. 4,095 mA)
    assign wCurrent_mA = {4'd0, rDataB};

    // Exact P (mW) = (V_mV * I_mA) / 1000  (Range: 0 .. 16,769 mW)
    // 1 / 1000 = 0.001 -> In Q26 fixed-point: round(2^26 / 1000) = 67109
    assign wPowerExact = (rDataA * wCurrent_mA) * 17'd67109;
    assign wPower_mW   = {9'd0, wPowerExact[40:26]};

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
//                    Arithmetic & 16-to-1 Output Mux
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

    always @(*) begin
        case (rSel)
            4'h0:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, wvSumSubOut};          // V + Vshunt
            4'h1:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, wvSumSubOut};          // V - Vshunt
            4'h2:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (~rDataB + 12'd1)};    // -Vshunt
            4'h3:    wvMuxOut = wPower_mW;                                           // Power P = (V * I) / 1000 in mW
            4'h4:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA & rDataB)};    // AND
            4'h5:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA | rDataB)};    // OR
            4'h6:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (~rDataA)};            // NOT A
            4'h7:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA ^ rDataB)};    // XOR
            4'h8:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA << rDataB)};   // SHL
            4'h9:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, (rDataA >> rDataB)};   // SHR
            4'hA:    wvMuxOut = {8'd0, wCurrent_mA};                                 // Current I = Vshunt / 1.0 in mA
            4'hB:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, rDataA};               // Raw CH0 Voltage in mV
            4'hC:    wvMuxOut = {{(OUT_BITS-NUM_BITS){1'b0}}, rDataB};               // Raw CH1 Shunt Voltage in mV
            4'hD:    wvMuxOut = {OUT_BITS{1'b0}};
            4'hE:    wvMuxOut = {OUT_BITS{1'b0}};
            4'hF:    wvMuxOut = {{(OUT_BITS-1){1'b0}}, 1'b1};
            default: wvMuxOut = {OUT_BITS{1'b0}};
        endcase
    end

endmodule