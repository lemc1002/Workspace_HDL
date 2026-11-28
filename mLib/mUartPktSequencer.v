//********************************************************************
// Module:      mUartPktSequencer
// Description: Latches a 24-bit word on a single button press and
//              sequentially transmits 3 bytes (MSB first) via UART TX.
//********************************************************************
module mUartPktSequencer (
	input  wire        iClk,
	input  wire        inRst,       // Active-low reset
	input  wire        iEnable,     // Active-high enable
	input  wire        inSendBtn,   // Debounced active-low pushbutton (KEY[0])
	input  wire [23:0] ivData24,    // 24-bit ALU result to transmit
	input  wire        iTxBusy,     // Busy status from mFSM_TxUART
	output reg  [7:0]  ovTxByte,    // Current byte routed to mDataFrameGenerator
	output reg         ornTxTrigger // Active-low 1-cycle pulse to mFSM_TxUART
);

	localparam [1:0] PKT_IDLE  = 2'd0,
	                 PKT_TRIG  = 2'd1,
	                 PKT_START = 2'd2,
	                 PKT_WAIT  = 2'd3;

	reg [1:0]  rState;
	reg [1:0]  rByteIdx;
	reg [23:0] rLatchedData;
	reg        rBtnPrev;

	// Falling-edge detection on active-low pushbutton
	wire wBtnFall = rBtnPrev & (~inSendBtn);

	always @(posedge iClk or negedge inRst) begin
		if (!inRst) begin
			rState       <= PKT_IDLE;
			rByteIdx     <= 2'd0;
			rLatchedData <= 24'd0;
			rBtnPrev     <= 1'b1;
			ornTxTrigger <= 1'b1;
		end else if (iEnable) begin
			rBtnPrev     <= inSendBtn;
			ornTxTrigger <= 1'b1; // Default idle high (active-low trigger)

			case (rState)
				PKT_IDLE: begin
					if (wBtnFall) begin
						rLatchedData <= ivData24; // Freeze coherent 24-bit reading
						rByteIdx     <= 2'd2;     // Start with MSB [23:16]
						rState       <= PKT_TRIG;
					end
				end

				PKT_TRIG: begin
					ornTxTrigger <= 1'b0;         // Assert 1-cycle active-low start pulse
					rState       <= PKT_START;
				end

				PKT_START: begin
					// Wait 1 cycle for mFSM_TxUART to register trigger and assert iTxBusy
					if (iTxBusy) begin
						rState <= PKT_WAIT;
					end
				end

				PKT_WAIT: begin
					// Wait until current byte finishes transmitting
					if (!iTxBusy) begin
						if (rByteIdx == 2'd0) begin
							rState <= PKT_IDLE;
						end else begin
							rByteIdx <= rByteIdx - 2'd1;
							rState   <= PKT_TRIG;
						end
					end
				end

				default: rState <= PKT_IDLE;
			endcase
		end
	end

	// Select active byte from latched 24-bit snapshot
	always @(*) begin
		case (rByteIdx)
			2'd2:    ovTxByte = rLatchedData[23:16]; // Byte 2 (MSB)
			2'd1:    ovTxByte = rLatchedData[15:8];  // Byte 1 (Middle)
			default: ovTxByte = rLatchedData[7:0];   // Byte 0 (LSB)
		endcase
	end

endmodule