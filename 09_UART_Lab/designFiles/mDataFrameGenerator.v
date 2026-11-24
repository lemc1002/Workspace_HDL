//********************************************************************
// Module:      mDataFrameGenerator
// Description: Builds UART parallel frame: {STOP, [PARITY], DATA, START}
//********************************************************************
module mDataFrameGenerator
#(
	parameter DATA_FRAME = 4'd10,     // 10 for 8N1 (1 start + 8 data + 1 stop), 11 with parity
	parameter DATA_WIDTH = 4'd08,     // Number of data bits
	parameter PARITY_EN  = 1'b0,      // 1 = include parity bit, 0 = no parity
	parameter ODD_PARITY = 1'b0       // 0 = even parity, 1 = odd parity
)
(
	input  wire                    iClk,
	input  wire                    inRst,          // Active-low reset
	input  wire                    iEnable,
	input  wire                    iLoad,          // Load pulse during LOAD_DATA state
	input  wire [DATA_WIDTH-1:0]   irvDataFrame,   // Byte to transmit
	output wire [DATA_FRAME-1:0]   ovParallelData  // Ready immediately on iLoad
);

	localparam START_BIT = 	1'b0;
	localparam STOP_BIT  = 	1'b1;

	reg 	[DATA_WIDTH-1:0] 	rData_q;
	reg 	[DATA_FRAME-1:0] 	rFrame_comb;

	wire 	[DATA_WIDTH-1:0] 	wActiveData;
	wire                  	wEvenParity;
	wire                  	wParityBit;

	// Use incoming byte immediately when iLoad is asserted; otherwise hold latched byte
	assign wActiveData = (iEnable && iLoad) ? irvDataFrame : rData_q;

	// Even parity: 1 if odd number of 1s in data; Odd parity: inverted
	assign wEvenParity = ^wActiveData;
	assign wParityBit  = ODD_PARITY ? ~wEvenParity : wEvenParity;

	// Latch data byte for reference/debug
	always @(posedge iClk or negedge inRst) begin
		if (!inRst) begin
			rData_q <= {DATA_WIDTH{1'b0}};
		end else if (iEnable && iLoad) begin
			rData_q <= irvDataFrame;
		end
	end

	// Build UART frame combinationally (LSB is transmitted first -> START_BIT)
	always @(*) begin
		rFrame_comb = {DATA_FRAME{STOP_BIT}};

		if (PARITY_EN && (DATA_FRAME >= (DATA_WIDTH + 3))) begin
			rFrame_comb = {STOP_BIT, wParityBit, wActiveData, START_BIT};
		end else if (!PARITY_EN && (DATA_FRAME >= (DATA_WIDTH + 2))) begin
			rFrame_comb = {STOP_BIT, wActiveData, START_BIT};
		end
	end

	assign ovParallelData = rFrame_comb;

endmodule