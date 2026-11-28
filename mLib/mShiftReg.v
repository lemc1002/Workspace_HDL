//********************************************************************
// Module:      mShiftReg
// Description: Right-shifting UART TX shift register (LSB-first output)
//********************************************************************
module mShiftReg
#(
	parameter SHREG_SIZE = 10
)
(
	input  wire                    iClk,
	input  wire                    inRst,
	input  wire                    iSerialShift,
	input  wire                    iParallelLoad,
	input  wire                    iSerialDataIn,
	input  wire [SHREG_SIZE-1:0]   iParallelDataIn,
	output wire                    oSQ,
	output wire [SHREG_SIZE-1:0]   oPQ
);

//********************************************************************
//                    Internal Signals
//********************************************************************
reg  [SHREG_SIZE-1:0] shiftreg;
reg  [SHREG_SIZE-1:0] nxt_shiftreg;
wire                  wEn;

//********************************************************************
//                    Continuous Assignments
//********************************************************************
assign wEn = iParallelLoad | iSerialShift;
assign oSQ = shiftreg[0];
assign oPQ = shiftreg;

//********************************************************************
//                    Sequential Logic
//********************************************************************
always @(posedge iClk or negedge inRst) begin
	if (!inRst) begin
		shiftreg <= {SHREG_SIZE{1'b1}}; // UART idle line is logic high (1)
	end else if (wEn) begin
		shiftreg <= nxt_shiftreg;
	end
end

//********************************************************************
//                    Combinational Logic
//********************************************************************
always @* begin
	nxt_shiftreg = shiftreg;
	if (iParallelLoad) begin
		nxt_shiftreg = iParallelDataIn;
	end else if (iSerialShift) begin
		nxt_shiftreg = {iSerialDataIn, shiftreg[SHREG_SIZE-1:1]};
	end
end

endmodule