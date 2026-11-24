//topFullDuplexUART
module topFullDuplexUART
#(
	 parameter 	BAUDRATE 		= 	9600,
	 parameter 	PRESCALER		= 	5208, //50_000_000/9_600
	 parameter 	N_PRESCALER		=	13, 
	 parameter	DATA_FRAME		=	4'd10,
	 parameter	N_DATA_FRAME	=	4'd4,
	 parameter	DATA_WIDTH		=	8'h8,
	 parameter	PARITY_EN		=	1'b0, // 1 = include parity bit, 0 = skip parity
	 parameter	ODD_PARITY		=	1'b0,	// 0 = even parity, 1 = odd parity
	 parameter	SAMPLE_MAX		=	4'd3,
	 parameter	NUM_DISP			= 	3,
	 parameter	NUM_BITS			= 	8
)
( 
	input 			CLOCK_50,
	input 	[3:0] KEY,			// Active-low pushbuttons: KEY[0]=Send, KEY[1]=Reset
	input				UART_RX,
	output			UART_TX,		//EVEN IS PAIRS 
	input 	[9:0] SW,
	output	[9:0] LEDR,
	output	[6:0] HEX0,
	output	[6:0] HEX1,
	output	[6:0] HEX2,
	output	[6:0] HEX3,
	output	[6:0] HEX4,
	output	[6:0] HEX5
);
//********************************************************************
//                    		Includes section
//********************************************************************

//********************************************************************
//                    		defines section
//********************************************************************

//********************************************************************
//                    Internal signals section
//									(wire and reg)
//********************************************************************
wire	[N_DATA_FRAME-1:0]	wvCntTx;
wire								wTickTx;
wire								wRstCntTx;
wire								wEnCntTx;
wire								wSerialShift;
wire								wLoadParallel;
wire								wEnable = 1'b1;
wire	[3:0]						woQ_Btn;
wire	[DATA_FRAME-1:0]		wvParallelData;
wire	[2:0]						wvTxPhase;

//******************************************************************
wire                  wTickRx;
wire                  wRstCntRx;
wire                  wEnCntRx;
wire                  wSerialShiftRx;
wire                  wLoadParallelRx;
wire                  wSmpCmdRx;
wire                  wVotedBitRx;
wire                  wDataValidRx;
wire                  wRxDone;
wire [5:0]            wvCntRx;
wire [DATA_WIDTH-1:0] wvRxParallelData;
reg  [1:0]            rRxSync;
reg [DATA_WIDTH-1:0] rRxByte;

//****************************************************************
	wire	[NUM_DISP*4-1:0]	wvBCD;
	wire	[6:0]					wvHex0;
	wire	[6:0]					wvHex1;
	wire	[6:0]					wvHex2;
	wire	[6:0]					wvHex3;
	wire	[6:0]					wvHex4;
	wire	[6:0]					wvHex5;

//********************************************************************
//                    Generate Section
//********************************************************************
  
//********************************************************************
//                    Continious Assignment
//********************************************************************
assign LEDR = {7'b0,woQ_Btn[2], woQ_Btn[1], woQ_Btn[0]};

assign HEX0[6:0] = wvHex0;
assign HEX1[6:0] = wvHex1;
assign HEX2[6:0] = wvHex2;
assign HEX3 = 7'b111_1110;
assign HEX4 = 7'b111_1110;
assign HEX5 = 7'b111_1110;

//	
//	assign HEX1[6:0] = wvHex1;
//	assign HEX2[6:0] = wvHex2;
//	assign HEX3[6:0] = wvHex3;
//	assign HEX4[6:0] = wvHex4;
//	assign HEX5[6:0] = wvHex5;

//********************************************************************
//                    Sequential logic section
//	(registered output) Reg (left side) (blocking = and non blocking <=)
//********************************************************************


//********************************************************************
//                    Combinatory logic section
//********************************************************************


//********************************************************************
//                    module instantiation section
//********************************************************************

 mdebouncer #(
		//.PRESCALER_MAX 	(			),
		//.N             	(			),
		.BTNS          	( 4		)	
	) u_mdebouncer 
	(
		.iClk    			( CLOCK_50	),
		.inRst   			( KEY[1]	),
		.iEnable 			( wEnable	),
		.iBtnA   			( KEY[3:0]	),
		.oQ_Btn  			( woQ_Btn	)
	);

mFSM_TxUART 
	#(
		.DATA_FRAME			( DATA_FRAME		),
		.DATA_WIDTH 		( DATA_WIDTH		),	//only the DATA
		.PARITY_EN			( PARITY_EN			)	//	1 = Include parity, 0 = parity off.
	)	 u_mFSM_UART_Tx 	
	(	
		.iClk					( CLOCK_50 			),
		.inRst				( woQ_Btn[1]		),
		.iEnable				( wEnable 			),
		.iHit					( wTickTx 			),
		.inTXSEND			( woQ_Btn[0] 		),	// Active-low pushbuttons (1 unpressed, 0 pressed). 
		.iShiftCount		( wvCntTx[N_DATA_FRAME-1:0] ),
		.orSerialShift		( wSerialShift 	),
		.orLoadParallel	( wLoadParallel 	),
		.orEnCnt				( wEnCntTx 			),
		.ornRstCnt			( wRstCntTx 		)
	);

	
mDataFrameGenerator
#(
		.DATA_FRAME 		( DATA_FRAME		),
		.DATA_WIDTH 		( DATA_WIDTH		),
		.PARITY_EN 			( PARITY_EN 		), // 1 = include parity bit, 0 = skip parity
		.ODD_PARITY 		( ODD_PARITY		)  // 0 = even parity, 1 = odd parity
) 		u_mDataFrameGenerator
(
		.iClk					( CLOCK_50			),
		.inRst				( woQ_Btn[1]    	),
		.iEnable				( wEnable       	),
		.iLoad				( wLoadParallel	),
		.irvDataFrame   	( SW[7:0]  			),
		.ovParallelData 	( wvParallelData	)
);

mShiftReg 
	#(
		.SHREG_SIZE			( DATA_FRAME 		) // Replace with desired size if different from default
    )	u_mShiftReg_Tx 
	 (
      .iClk					( CLOCK_50 			),
      .inRst          	( woQ_Btn[1]		),
      .iSerialShift   	( wSerialShift		),
      .iParallelLoad  	( wLoadParallel 	),
      .iSerialDataIn  	( 1'b1 				),
      .iParallelDataIn	( wvParallelData	),
      .oSQ            	( UART_TX			),
      .oPQ            	(  )
    );
 
mUnitCounter
	#(
		.CNT_SIZE			( N_PRESCALER 		),
		.MAX_CNT				( PRESCALER 		)
	)	u_mPrescaler_ins
	(
		.iClk    			( CLOCK_50			),
		.inRst   			( woQ_Btn[1]		),
		.iEnable 			( wEnCntTx			),
		.iUpDown 			( 1'b1				),
		.iLoadMode			( 1'b0				), // means not load a specific value
		.ivLoadData			( {N_PRESCALER{1'b0}}), //not required
		.ovCnt   			( 						),
		.oMaxHit 			( wTickTx			)
   );

mUnitCounter
	#(
      .CNT_SIZE			( N_DATA_FRAME		),
		.MAX_CNT				( DATA_FRAME		)
	)	u_mFrame_cnt_TX		 
	(		 
		.iClk    			( CLOCK_50			),
		.inRst   			( wRstCntTx			),
		.iEnable 			( wTickTx			),
		.iUpDown 			( 1'b1				),
		.iLoadMode			( 1'b0				), // means not load a specific value
		.ivLoadData			( {N_DATA_FRAME{1'b0}}), //not required
      .ovCnt   			( wvCntTx			),
      .oMaxHit 			(  					)
	);

//************ RX SIDE *****************	
	
	
mFSM_RxUART #(
		.DATA_FRAME     	( DATA_FRAME       	),
		.DATA_WIDTH     	( DATA_WIDTH       	),
		.PARITY_EN      	( PARITY_EN        	),
		.SAMPLE_MAX     	( 2'd3             	)
) 		u_mFSM_RxUART (		
		.iClk           	( CLOCK_50         	),
		.inRst          	( woQ_Btn[1]       	),
		.iEnable        	( wEnable          	),
		.iHit           	( wTickRx          	),
		.iDataValid     	( wDataValidRx     	),
		.iVotedBit      	( wVotedBitRx      	),
		.iShiftCount    	( wvCntRx          	),
		.iRxBit		     	( rRxSync[1]       	),
		.orSerialShift  	( wSerialShiftRx   	),
		.orEnCnt        	( wEnCntRx         	),
		.ornRstCnt      	( wRstCntRx        	),
		.orSmpCmd       	( wSmpCmdRx        	),
		.orRxDone       	( wRxDone          	)
);
	 
mDataScreener 
		u_mDataScreener (
    .iClk           ( CLOCK_50         ),
    .inRst          ( woQ_Btn[1]       ),
    .iEnable        ( wEnable          ),
    .iSmpCmd        ( wSmpCmdRx        ),
    .iSampleTick    ( wTickRx          ),
    .iRxBit         ( rRxSync[1]       ),
    .orVotedBit     ( wVotedBitRx      ),
    .orDataValid    ( wDataValidRx     )
);

mShiftReg #(
    .SHREG_SIZE     ( DATA_WIDTH       )
) u_mShiftReg_RX (
    .iClk           ( CLOCK_50         ),
    .inRst          ( woQ_Btn[1]       ),
    .iSerialShift   ( wSerialShiftRx   ),
    .iParallelLoad  ( 1'b0             ),
    .iSerialDataIn  ( wVotedBitRx      ),
    .iParallelDataIn( {DATA_FRAME{1'b0}} ),
    .oSQ            (                  ),
    .oPQ            ( wvRxParallelData )
);

// 1. RX Sample-Rate Prescaler (Generates wTickRx)
mUnitCounter #(
		.CNT_SIZE   ( N_PRESCALER           ),
		.MAX_CNT    ( 13'd650       )  // AI: Changes RX oversampling from 3x to 8x (651 clocks per tick), allowing the FSM to align 3 majority-vote samples directly over the center of each bit (37.5%, 50%, 62.5%) instead of drifting into adjacent bits.
) 		u_mPrescaler_ins_Rx (
		.iClk       ( CLOCK_50              ),
		.inRst      ( woQ_Btn[1] && wEnCntRx ),// Held at 0 in IDLE so first tick aligns with Start edge
		.iEnable    ( wEnCntRx              ), // Enabled by mFSM_RxUART.orEnCnt
		.iUpDown    ( 1'b1                  ),
		.iLoadMode  ( 1'b0                  ),
		.ivLoadData ( {N_PRESCALER{1'b0}}   ),
		.ovCnt      (                       ),
		.oMaxHit    ( wTickRx               )  // <-- Drives FSM, DataScreener, and Frame Counter
);

// 2. RX Sample Counter (Counts wTickRx pulses per state)
mUnitCounter #(
    .CNT_SIZE   ( 6                     ),
    .MAX_CNT    ( 6'd63                 )  // Let FSM reset via wRstCntRx rather than auto-wrapping
) u_mFrame_cnt_RX (
    .iClk       ( CLOCK_50              ),
    .inRst      ( wRstCntRx             ), // Reset by FSM in IDLE and *_RST states
    .iEnable    ( wTickRx               ), // Increments once per wTickRx pulse
    .iUpDown    ( 1'b1                  ),
    .iLoadMode  ( 1'b0                  ),
    .ivLoadData ( 5'd0                  ),
    .ovCnt      ( wvCntRx               ),
    .oMaxHit    (                       )
);

	mbin2bcd
	#(
		.NUM_DIGITS(NUM_DISP),
		.NUM_BITS(NUM_BITS) //ivBinary lenght without sign
	)
	mbin2bcd_Rx(
		.ivBinary(rRxByte), //to preserve the magnitud without sign
		.ovBCD(wvBCD)
	);

    // HEX1: Hundredths Tens (0.1s)
    m7SegDisp 
	 m7hex1 (
        .ivSeg  (wvBCD[3:0]),
        .ov7Seg (wvHex0)
    );

    // HEX2: Seconds Ones (1s)
    m7SegDisp 
	 m7hex2 (
        .ivSeg  (wvBCD[7:4]),
        .ov7Seg (wvHex1)
    );

    // HEX3: Seconds Tens (10s)
    m7SegDisp 
	 m7hex3 (
        .ivSeg  (wvBCD[11:8]),
        .ov7Seg (wvHex2)
    );
//
//    // HEX4: Minutes Ones (1min)
//    m7SegDisp m7segDT (
//        .ivSeg  (wvMOnes),
//        .ov7Seg (wvHex4)
//    );
//
//    // HEX5: Minutes Tens (10min) - Fixed assignment to wvHex5
//    m7SegDisp m7segA (
//        .ivSeg  (wvMTens),
//        .ov7Seg (wvHex5)
//    );

// 2. 2-FF Synchronizer for asynchronous UART_RX pin:
always @(posedge CLOCK_50 or negedge woQ_Btn[1]) begin
    if (!woQ_Btn[1])
        rRxSync <= 2'b11;
    else
        rRxSync <= {rRxSync[0], UART_RX};
end



always @(posedge CLOCK_50 or negedge woQ_Btn[1]) begin
    if (!woQ_Btn[1])
        rRxByte <= {DATA_WIDTH{1'b0}};
    else if (wRxDone)
        rRxByte <= wvRxParallelData;
end
endmodule

//
//mDataScreener #(
//    .DATA_FRAME(),
//    .DATA_WIDTH(),
//    .PARITY_EN(),
//    .ODD_PARITY()
//) 
//u_mDataScreener (
//    .iClk(),
//    .inRst(),
//    .iEnable(),
//    .iSampleTick(),
//    .iRxBit(),
//    .iSmpCmd(),
//    .orVotedBit(),
//    .oDataValid()
//);