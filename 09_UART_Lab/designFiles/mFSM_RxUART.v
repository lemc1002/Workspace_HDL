module mFSM_RxUART
#(
	parameter 	DATA_FRAME 		=	8'd10,
	parameter 	DATA_WIDTH 		=	8'h8,		//only the DATA
	parameter	PARITY_EN		=	1'b1,		//	1 = Include parity, 0 = parity off
	parameter	SAMPLE_MAX		=	2'd3
)
(
	input						iClk,
	input						inRst,
	input						iEnable,
	input						iHit,
	input						iDataValid,       // From mDataScreener.oDataValid
   input  					iVotedBit,        // From mDataScreener.orVotedBit
	input		[5:0]			iShiftCount,		//MAX 4bits (16data)
	input						iRxBit,
	
	//Counter signal control
	output	reg			orSerialShift,
	output	reg			orEnCnt,
	output	reg			ornRstCnt,
	output	reg			orSmpCmd,
	output	reg			orRxDone	// Command orLoadParallel (same purpose)
	
//	output	reg	[2:0]	ovrTxPhase
);
//********************************************************************
//        		      	Include section
//********************************************************************

	
//********************************************************************
//                    	defines section
//								 local param
//********************************************************************
	localparam [3:0] IDLE        		= 4'd0;
	localparam [3:0] DATA_CERT   		= 4'd1;
	localparam [3:0] HOLD_RST			= 4'd3; // Resets counter after Start-bit check
   localparam [3:0] HOLD				= 4'd4; // Waits until middle of Data Bit 0
	localparam [3:0] TMR_MID_RST 		= 4'd5;
	localparam [3:0] TMR_MID_CNT 		= 4'd6;
	localparam [3:0] TMR_TRNS_RST 	= 4'd7;
	localparam [3:0] TMR_TRNS_CNT 	= 4'd8;
	localparam [3:0] READ_PARITY_RST	= 4'd9;
	localparam [3:0] READ_PARITY 		= 4'd10;
	localparam [3:0] READ_STOP   		= 4'd11;
	localparam [3:0] READ_STP_RST		= 4'd12;
	
	localparam [2:0] HOLD_TICKS      = 3'd67;
	localparam integer DATA_SAMPLES_TOTAL = ((DATA_WIDTH - 1) * 8); // 7 * 3 = 21

//********************************************************************
//                    Internal signals section
//									(wire and reg)
//********************************************************************
	reg	[3:0]	state;
	reg	[3:0]	next_state;

//********************************************************************
//					                    FSM
//								(State register PREOUTS)
//********************************************************************
    always @(posedge iClk, negedge inRst) 
	 begin
        if (!inRst)
            state <= IDLE; 
        else if (iEnable)
            state <= next_state;
    end
//********************************************************************
//	
//                   		STATE SEQUENCE
//********************************************************************	 
	
always @(*) begin
    next_state = state;

    case (state)
        IDLE:            if (!iRxBit)                                          next_state = DATA_CERT;
        DATA_CERT:       if (iHit && (iShiftCount >= (SAMPLE_MAX - 1)))        next_state = HOLD_RST;
        HOLD_RST:                                                              next_state = (iVotedBit == 1'b0) ? HOLD : IDLE;
        HOLD:            if (iHit && (iShiftCount >= (HOLD_TICKS - 1)))        next_state = TMR_MID_RST;
        TMR_MID_RST:                                                           next_state = TMR_MID_CNT;
        TMR_MID_CNT: if (iHit && (iShiftCount >= 6'd7)) 									next_state = TMR_TRNS_RST;
        TMR_TRNS_RST:                                                          next_state = TMR_TRNS_CNT;
        TMR_TRNS_CNT: begin
            if (iHit && (iShiftCount >= (DATA_SAMPLES_TOTAL - 1))) begin
                if (PARITY_EN)                                                 next_state = READ_PARITY_RST;
                else                                                           next_state = READ_STP_RST;
            end
        end
        READ_PARITY_RST:                                                       next_state = READ_PARITY;
        READ_PARITY:     if (iHit && (iShiftCount >= (SAMPLE_MAX - 1)))        next_state = READ_STP_RST;
        READ_STP_RST:                                                          next_state = READ_STOP;
        READ_STOP:       if (iDataValid)                                       next_state = IDLE; // Exits 1 cycle after 3rd Stop sample, once iVotedBit is valid
        default:                                                               next_state = IDLE;
    endcase
end//always *

//********************************************************************
//                   State Register
//********************************************************************
always @(*) begin
		orSerialShift  =	1'b0;
		orSmpCmd			=	1'b0;
		orEnCnt        =	1'b0;
		ornRstCnt      =	1'b1;
		orRxDone       =	1'b0;

		case (state)
			IDLE: begin
				ornRstCnt 		= 1'b0;
			end

			DATA_CERT: begin
				orEnCnt        =	1'b1;
				orSmpCmd			=	1'b1;	
			end
			
			HOLD_RST: begin
				  ornRstCnt 	= 1'b0; // Clean Moore reset of sample counter
				  orEnCnt   	= 1'b1;
				  orSmpCmd  	= 1'b0; // Do not sample during hold
			end

			 HOLD: begin
				  orEnCnt   	= 1'b1;
				  orSmpCmd  	= 1'b0; // Wait out alignment delay without sampling
			 end

			TMR_MID_RST: begin
				ornRstCnt      =	1'b0;
				orEnCnt        =	1'b1;
				orSmpCmd			=	1'b1;

			end
			
TMR_MID_CNT: begin
				 orEnCnt       = 1'b1;
				 orSmpCmd      = (iShiftCount < SAMPLE_MAX);
				 orSerialShift = iDataValid; // Captures D0's iDataValid pulse at tick 3!
			end

			TMR_TRNS_RST: begin
				 ornRstCnt     = 1'b0;
				 orEnCnt       = 1'b1;
				 orSmpCmd      = 1'b1;
				 orSerialShift = iDataValid; // Captures D0's delayed iDataValid pulse!
			end

			TMR_TRNS_CNT: begin
            orEnCnt       = 1'b1;
            orSmpCmd      = (iShiftCount[2:0] < SAMPLE_MAX);
            orSerialShift = iDataValid; // Captures D1..D6
        end

			READ_PARITY_RST: begin
				 ornRstCnt     = 1'b0;
				 orEnCnt       = 1'b1;
				 orSmpCmd      = 1'b1;
				 orSerialShift = iDataValid; // Captures D7's delayed iDataValid pulse!
			end

			READ_PARITY: begin
				 orEnCnt       = 1'b1;
				 orSmpCmd      = 1'b1;
				 orSerialShift = 1'b0;       // Do not shift parity into data register
			end

			READ_STP_RST: begin
				 ornRstCnt     = 1'b0;
				 orEnCnt       = 1'b1;
				 orSmpCmd      = 1'b1;
				 orSerialShift = (!PARITY_EN) ? iDataValid : 1'b0; // Captures D7 if no parity
			end
			
			READ_STOP: begin
            orEnCnt       = 1'b1;
            orSmpCmd      = (iShiftCount < SAMPLE_MAX);
            orSerialShift = 1'b0;
            if (iDataValid && (iVotedBit == 1'b1)) begin
                orRxDone  = 1'b1;
            end
        end
			default: begin
				ornRstCnt = 1'b0;
			end
		endcase
	end

endmodule