`timescale 1ns / 1ps

module tb_mShiftReg;

    // Parameters
    parameter CLK_PERIOD = 10;
    parameter SHREG_SIZE = 11;
    
    // Inputs to DUT
    reg iClk;
    reg inRst;
    reg iSerialShift;
    reg iParallelLoad;
    reg iSerialDataIn;
    reg [SHREG_SIZE-1:0] iParallelDataIn;

    // Outputs from DUT
    wire oSQ;
    wire [SHREG_SIZE-1:0] oPQ;

    // Instantiate the Device Under Test (DUT)
    mShiftReg #(
        .SHREG_SIZE(SHREG_SIZE)
    ) dut (
        .iClk(iClk),
        .inRst(inRst),
        .iSerialShift(iSerialShift),
        .iParallelLoad(iParallelLoad),
        .iSerialDataIn(iSerialDataIn),
        .iParallelDataIn(iParallelDataIn),
        .oSQ(oSQ),
        .oPQ(oPQ)
    );

    // Clock Generation
    always #(CLK_PERIOD/2) iClk = ~iClk;

    // Test Sequence
    initial begin
        // Setup monitoring to observe changes
        $monitor("Time: %0t | inRst: %b | Load: %b | Shift: %b | SerialIn: %b | oPQ (Hex): %h | oSQ (MSB): %b", 
                 $time, inRst, iParallelLoad, iSerialShift, iSerialDataIn, oPQ, oSQ);

        // 1. Initialize Inputs
        iClk = 0;
        inRst = 0; // Assert active-low reset
        iSerialShift = 0;
        iParallelLoad = 0;
        iSerialDataIn = 0;
        iParallelDataIn = 11'h000;

        // 2. Apply Reset
        #(CLK_PERIOD * 2);
        inRst = 1; // De-assert reset, oPQ should be 11'h001
        #(CLK_PERIOD * 2);

        // 3. Test Parallel Load
        iParallelDataIn = 11'h5AA; // Load a recognizable alternating pattern
        iParallelLoad = 1;
        #(CLK_PERIOD);
        iParallelLoad = 0; // Return to hold state
        #(CLK_PERIOD * 2);

        // 4. Test Serial Shift (Left Shift)
        // Shift in a '1'
        iSerialDataIn = 1;
        iSerialShift = 1;
        #(CLK_PERIOD);
        
        // Shift in a '0'
        iSerialDataIn = 0;
        #(CLK_PERIOD);
        
        // Shift in another '1'
        iSerialDataIn = 1;
        #(CLK_PERIOD);
        
        // 5. Test Hold State (Both Load and Shift are 0)
        iSerialShift = 0;
        #(CLK_PERIOD * 3);

        // 6. Test Priority (Parallel Load while Serial Shift is high)
        iParallelDataIn = 11'h7FF; // Load all 1s
        iParallelLoad = 1;
        iSerialShift = 1; // Load should take priority based on your combinational logic
        #(CLK_PERIOD);
        iParallelLoad = 0;
        iSerialShift = 0;
        #(CLK_PERIOD * 2);

        $display("Simulation Complete.");
        $stop;
    end

endmodule