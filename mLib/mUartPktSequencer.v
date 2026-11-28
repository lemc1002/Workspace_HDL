//********************************************************************
// Module:      mUartPktSequencer
// Description: Formats a 17-bit power reading into a 4-byte framed
//              packet: [0]=0xAA, [1]={7'd0, P[16]}, [2]=P[15:8], [3]=P[7:0].
//              Supports continuous decimated streaming or manual trigger.
//********************************************************************
module mUartPktSequencer #(
    parameter SAMPLE_DIV = 16'd50   // 50.5 kSPS / 50 = ~1,010 scope samples/sec
) (
    input  wire        iClk,
    input  wire        inRst,
    input  wire        iEnable,
    input  wire        iAutoStream,  // 1 = Continuous scope stream (SW[8]), 0 = Manual KEY[0]
    input  wire        iDataValid,   // 1-clk pulse from mALUlogic (oValid)
    input  wire        inSendBtn,    // Debounced KEY[0] for manual single-shot
    input  wire [16:0] ivPower17,    // 17-bit Power in mW (0..74,433)
    input  wire        iTxBusy,
    output reg  [7:0]  ovTxByte,
    output reg         ornTxTrigger
);

    localparam [7:0] SYNC_HEADER = 8'hAA;

    localparam [1:0] PKT_IDLE  = 2'd0,
                     PKT_TRIG  = 2'd1,
                     PKT_START = 2'd2,
                     PKT_WAIT  = 2'd3;

    reg [1:0]  rState;
    reg [1:0]  rByteIdx;
    reg [16:0] rLatchedPower;
    reg        rBtnPrev;
    reg [15:0] rDecimCnt;

    wire wBtnFall      = rBtnPrev & (~inSendBtn);
    wire wDecimTick    = iAutoStream && iDataValid && (rDecimCnt >= (SAMPLE_DIV - 16'd1));
    wire wStartPacket  = wBtnFall || wDecimTick;

    // Sample-rate decimator (reduces 50.5 kSPS ADC rate to ~1 kSPS for 115200 baud UART)
    always @(posedge iClk or negedge inRst) begin
        if (!inRst) begin
            rDecimCnt <= 16'd0;
        end else if (iEnable && iAutoStream && iDataValid) begin
            if (rDecimCnt >= (SAMPLE_DIV - 16'd1))
                rDecimCnt <= 16'd0;
            else
                rDecimCnt <= rDecimCnt + 16'd1;
        end else if (!iAutoStream) begin
            rDecimCnt <= 16'd0;
        end
    end

    // 4-Byte Frame Sequencer: [0]=0xAA, [1]={7'd0, P[16]}, [2]=P[15:8], [3]=P[7:0]
    always @(posedge iClk or negedge inRst) begin
        if (!inRst) begin
            rState        <= PKT_IDLE;
            rByteIdx      <= 2'd0;
            rLatchedPower <= 17'd0;
            rBtnPrev      <= 1'b1;
            ornTxTrigger  <= 1'b1;
        end else if (iEnable) begin
            rBtnPrev     <= inSendBtn;
            ornTxTrigger <= 1'b1;

            case (rState)
                PKT_IDLE: begin
                    if (wStartPacket) begin
                        rLatchedPower <= ivPower17;
                        rByteIdx      <= 2'd0;
                        rState        <= PKT_TRIG;
                    end
                end

                PKT_TRIG: begin
                    ornTxTrigger <= 1'b0;
                    rState       <= PKT_START;
                end

                PKT_START: begin
                    if (iTxBusy)
                        rState <= PKT_WAIT;
                end

                PKT_WAIT: begin
                    if (!iTxBusy) begin
                        if (rByteIdx == 2'd3) begin
                            rState <= PKT_IDLE;
                        end else begin
                            rByteIdx <= rByteIdx + 2'd1;
                            rState   <= PKT_TRIG;
                        end
                    end
                end

                default: rState <= PKT_IDLE;
            endcase
        end
    end

    always @(*) begin
        case (rByteIdx)
            2'd0:    ovTxByte = SYNC_HEADER;                 // Byte 0: 0xAA sync marker
            2'd1:    ovTxByte = {7'd0, rLatchedPower[16]};   // Byte 1: Power MSB
            2'd2:    ovTxByte = rLatchedPower[15:8];         // Byte 2: Power MID
            default: ovTxByte = rLatchedPower[7:0];          // Byte 3: Power LSB
        endcase
    end

endmodule