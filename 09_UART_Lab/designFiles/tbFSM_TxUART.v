`timescale 1ns / 1ps

module tb_mFSM_TxUART;

    // Parameters
    parameter CLK_PERIOD = 10;
    parameter FRAME_LENGHT = 8;
    
    // Inputs to DUT
    reg iClk;
    reg inRst;
    reg iEnable;
    reg iHit;
    reg inTXSEND;
    reg [3:0] iShiftCount;

    // Outputs from DUT
    wire orSerialShift;
    wire orLoadParallel;
    wire orEnCnt;
    wire ornRstCnt;

    // Instantiate the Device Under Test (DUT)
    mFSM_TxUART #(
        .BAUDRATE(9600),
        .FRAME_LENGHT(FRAME_LENGHT)
    ) dut (
        .iClk(iClk),
        .inRst(inRst),
        .iEnable(iEnable),
        .iHit(iHit),
        .inTXSEND(inTXSEND),
        .iShiftCount(iShiftCount),
        .orSerialShift(orSerialShift),
        .orLoadParallel(orLoadParallel),
        .orEnCnt(orEnCnt),
        .ornRstCnt(ornRstCnt)
    );

    // Clock Generation
    always #(CLK_PERIOD/2) iClk = ~iClk;

    // Test Sequence
    initial begin
        // 1. Initialize Inputs
        $display("Starting UART FSM Simulation...");
        iClk = 0;
        inRst = 0;      // Assert active-low reset
        iEnable = 0;
        iHit = 0;
        inTXSEND = 1;   // De-assert active-low send command
        iShiftCount = 0;

        // 2. Apply Reset and Enable
        #(CLK_PERIOD * 5);
        inRst = 1;
        iEnable = 1;
        #(CLK_PERIOD * 2);

        // 3. Trigger Transmission
        // Transitions: IDLE -> LOAD_DATA -> SEND_START -> WAIT
        inTXSEND = 0; 
        #(CLK_PERIOD);
        inTXSEND = 1; 

        // Give FSM time to traverse LOAD_DATA and SEND_START, arriving at WAIT
        #(CLK_PERIOD * 2);

        // 4. Simulate the Data Shifting Loop
        // Loop runs until iShiftCount reaches FRAME_LENGHT
        repeat (FRAME_LENGHT) begin
            // Trigger baud rate tick (iHit)
            iHit = 1;
            #(CLK_PERIOD); 
            iHit = 0; // FSM transitions: WAIT -> SHIFT
            
            // Increment the external counter simulation while in SHIFT state
            iShiftCount = iShiftCount + 1;
            #(CLK_PERIOD); // FSM transitions: SHIFT -> WAIT (or SEND_PARITY on last iteration)
        end

        // 5. Allow FSM to finish 
        // Transitions: SEND_PARITY -> IDLE
        #(CLK_PERIOD * 4);

        $display("Simulation Complete.");
        $stop;
    end

endmodule