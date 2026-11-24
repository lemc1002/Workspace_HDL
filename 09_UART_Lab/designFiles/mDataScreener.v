module mDataScreener
#(
	parameter DATA_FRAME = 4'd10,     // 10 for 8N1 (1 start + 8 data + 1 stop), 11 with parity
	parameter DATA_WIDTH = 4'd08,     // Number of data bits
	parameter PARITY_EN  = 1'b0,      // 1 = include parity bit, 0 = no parity
	parameter ODD_PARITY = 1'b0       // 0 = even parity, 1 = odd parity
)
(
	input						iClk,
	input						inRst,
	input						iEnable,
	input						iSampleTick,
	input						iRxBit,       		// 1-bit noisy serial input
	input						iSmpCmd,
	
	output	reg			orVotedBit,			// Majority-voted clean output bit
	output	reg			orDataValid			// 1-cycle pulse indicating all 3 samples are done
	
);

//********************************************************************
//                    Internal signals section
//									(wire and reg)
//********************************************************************
	// Parallel output from the 3-bit mShiftReg instance (three samples)
    wire [2:0] wSampleMem;
	 wire			wMajorityVote;
    
    // Counter to track 0, 1, 2 (3 total samples)
    reg  [1:0] rSampleCnt;
    reg  [1:0] nxt_SampleCnt;
    reg        nxt_VotedBit;
    reg        nxt_DataValid;

//********************************************************************
//                    Continious Assignment
//********************************************************************

assign wMajorityVote = (wSampleMem[2] & wSampleMem[1]	)| 
                       (wSampleMem[1] & iRxBit			)| 
                       (wSampleMem[2] & iRxBit			);

//********************************************************************
//                    Sequential logic section
//	(registered output) Reg (left side) (blocking = and non blocking <=)
//********************************************************************
always @(posedge iClk or negedge inRst) begin
        if (!inRst) begin
            rSampleCnt <= 2'd0;
            orVotedBit  <= 1'b1; // UART idle high
            orDataValid <= 1'b0;
        end else begin
            rSampleCnt 	<= nxt_SampleCnt;
            orVotedBit  <= nxt_VotedBit;
            orDataValid 	<= nxt_DataValid;
        end
    end

//********************************************************************
//                    Combinatory logic section (Next State)
//********************************************************************
// Sequential / Combinational reset when !iSmpCmd:
always @* begin
    nxt_SampleCnt = rSampleCnt;
    nxt_VotedBit  = orVotedBit;
    nxt_DataValid = 1'b0;

    if (iSampleTick) begin
        if (!iSmpCmd) begin
            nxt_SampleCnt = 2'd0;
        end else if (rSampleCnt == 2'd2) begin
            nxt_VotedBit  = wMajorityVote;
            nxt_DataValid = 1'b1;
            nxt_SampleCnt = 2'd0;
        end else begin
            nxt_SampleCnt = rSampleCnt + 2'd1;
        end
    end else if (!iSmpCmd) begin
        nxt_SampleCnt = 2'd0;
    end
end

//********************************************************************
//                    module instantiation section
//********************************************************************
//********************************************************************
    // Instantiate mShiftReg as the 3-bit Sample Memory
    // Note: Because mShiftReg shifts right ({iSerialDataIn, shiftreg[2:1]}):
    //   - On tick 1: Sample 1 enters wSampleMem[2]
    //   - On tick 2: Sample 1 moves to wSampleMem[1], Sample 2 enters wSampleMem[2]
    //   - On tick 3: wSampleMem[2:1] holds Samples 2 & 1, while iRxBit is Sample 3
    //********************************************************************
    mShiftReg #(
        .SHREG_SIZE(3)
    ) u_SampleMemory (
        .iClk            (iClk),
        .inRst           (inRst),
        .iSerialShift    (iEnable && iSampleTick && iSmpCmd), 	// Shift in a new sample on every tick
        .iParallelLoad   (1'b0),				// Unused
        .iSerialDataIn   (iRxBit),      	// Serial input from UART Rx line
        .iParallelDataIn (3'b000),      	// Unused
        .oSQ             (),            	// Unused
        .oPQ             (wSampleMem)   	// Exposes stored samples to majority gates
    );
	 
endmodule