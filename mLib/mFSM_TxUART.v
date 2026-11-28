module mFSM_TxUART
#(
	parameter 	DATA_FRAME 		= 8'd10,
	parameter 	DATA_WIDTH 		= 8'h8, 	// Only the DATA
	parameter	PARITY_EN		= 1'b1	// 1 = Include parity, 0 = parity off.
)
(
	input 				iClk,
	input 				inRst,
	input				iEnable,
	input				iHit,
	input				inTXSEND,		// Active-low trigger
	input		[3:0]	iShiftCount,	// MAX 4 bits (16 data)
	
	output reg			orSerialShift,
	output reg			orLoadParallel,
	output reg			orEnCnt,
	output reg			ornRstCnt,
	output wire			oBusy			// High whenever FSM is actively transmitting
);

//********************************************************************
//                    	Defines section
//********************************************************************
	localparam [2:0] 		IDLE        	= 3'd0;
	localparam [2:0] 		LOAD_DATA   	= 3'd1;
	localparam [2:0] 		SEND_START  	= 3'd2;
	localparam [2:0] 		SHIFT_DATA  	= 3'd3;
	localparam [2:0] 		SEND_PARITY 	= 3'd4;
	localparam [2:0] 		SEND_STOP   	= 3'd5;
	localparam integer 	LAST_BIT_IDX 	= (DATA_FRAME - 1);
          
//********************************************************************
//                    Internal signals section
//********************************************************************
	reg	[2:0]	state;
	reg	[2:0]	next_state;
	reg       	rTxSendPrev;

//********************************************************************
//                    Assign logic section
//********************************************************************
	assign oBusy = (state != IDLE);

//********************************************************************
//					                    FSM
//********************************************************************
	// Single-press falling-edge detection (1 -> 0)
	wire wTxTrigger = rTxSendPrev & (~inTXSEND);

	always @(posedge iClk or negedge inRst) begin
		if (!inRst) begin
			rTxSendPrev <= 1'b1;
		end else if (iEnable) begin
			rTxSendPrev <= inTXSEND;
		end
	end
	
	always @(posedge iClk or negedge inRst) begin
		if (!inRst)
			state <= IDLE; 
		else if (iEnable)
			state <= next_state;
	end
	 
//********************************************************************
//                    STATE SEQUENCE
//********************************************************************	 
	always @(*) begin
		next_state = state;

		case (state)
			IDLE: begin
				if (wTxTrigger)
					next_state = LOAD_DATA;
			end

			LOAD_DATA: begin
				next_state = SEND_START;
			end

			SEND_START: begin
				if (iHit)
					next_state = SHIFT_DATA;
			end

			// Shift data bits (and optional parity bit) on each baud tick
			SHIFT_DATA: begin
				if (iHit && (iShiftCount >= (LAST_BIT_IDX - 1))) begin
					if (PARITY_EN)
						next_state = SEND_PARITY;
					else
						next_state = SEND_STOP;
				end
			end

			SEND_PARITY: begin
				if (iHit)
					next_state = SEND_STOP;
			end

			SEND_STOP: begin
				if (iHit)
					next_state = IDLE;
			end

			default: next_state = IDLE;
		endcase
	end

//********************************************************************
//                   Output Decode
//********************************************************************
	always @(*) begin
		orLoadParallel = 1'b0;
		orSerialShift  = 1'b0;
		orEnCnt        = 1'b0;
		ornRstCnt      = 1'b1;

		case (state)
			IDLE: begin
				ornRstCnt = 1'b0;
			end

			LOAD_DATA: begin
				orLoadParallel = 1'b1;
				ornRstCnt      = 1'b0;
			end

			SEND_START: begin
				orEnCnt = 1'b1;
				if (iHit)
					orSerialShift = 1'b1;
			end

			SHIFT_DATA: begin
				orEnCnt = 1'b1;
				if (iHit)
					orSerialShift = 1'b1;
			end

			SEND_PARITY: begin
				orEnCnt = 1'b1;
				if (iHit)
					orSerialShift = 1'b1;
			end

			SEND_STOP: begin
				orEnCnt = 1'b1;
			end

			default: begin
				ornRstCnt = 1'b0;
			end
		endcase
	end

endmodule