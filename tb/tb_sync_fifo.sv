
`timescale 1ns/1ps

module tb_sync_fifo;

    // ==========================================
    // 1. Clock and reset signals
    // ==========================================

    reg clk;
    reg rst_n;

    // ==========================================
    // 2. FIFO input signals
    // ==========================================

    reg wr_en;
    reg rd_en;
    reg [31:0] din;

    // ==========================================
    // 3. FIFO output signals
    // ==========================================

    wire full;
    wire empty;
    wire overflow;
    wire underflow;

    wire [31:0] data_out;
    wire data_out_valid;
    wire [4:0] level;

    // ==========================================
    // 4. Device Under Test (DUT)
    // ==========================================

    sync_fifo #(
        .DATA_WIDTH(32),
        .DEPTH(16)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .wr_en(wr_en),
        .din(din),

        .rd_en(rd_en),

        .full(full),
        .empty(empty),
        .overflow(overflow),
        .underflow(underflow),

        .data_out(data_out),
        .data_out_valid(data_out_valid),

        .level(level)
    );

    // ==========================================
    // 5. Clock generation
    // ==========================================

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // ==========================================
    // 6. Write task
    // ==========================================

    task fifo_write(input [31:0] data);
    begin
        @(negedge clk);

        wr_en = 1;
        din = data;

        @(negedge clk);

        wr_en = 0;
        din = 0;
    end
    endtask

    // ==========================================
    // 7. Read task with data verification
    // ==========================================

    task fifo_read(input [31:0] expected_data);
    begin
        @(negedge clk);

        rd_en = 1;

        @(posedge clk);
        #1;

        if (data_out_valid !== 1'b1) begin
            $display("FAIL: Read valid signal not asserted");
            $fatal(1);
        end

        if (data_out !== expected_data) begin
            $display("FAIL: Expected %h, Received %h",
                     expected_data, data_out);
            $fatal(1);
        end

        $display("PASS: Read data = %h", data_out);

        @(negedge clk);

        rd_en = 0;
    end
    endtask

    // ==========================================
    // 8. Main test sequence
    // ==========================================

    integer i;

    initial begin

        // Initialize signals
        wr_en = 0;
        rd_en = 0;
        din = 0;
        rst_n = 0;

        // Generate waveform file
        $dumpfile("sim/fifo_wave.vcd");
        $dumpvars(0, tb_sync_fifo);

        $display("--------------------------------");
        $display("      FIFO TEST STARTED");
        $display("--------------------------------");

        // Reset
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        #1;

        if (empty !== 1'b1 || level !== 0) begin
            $display("FAIL: Reset verification");
            $fatal(1);
        end

        $display("PASS: Reset verification");

        // --------------------------------------
        // TEST 1: Write and read one value
        // --------------------------------------

        fifo_write(32'hAABBCCDD);

        fifo_read(32'hAABBCCDD);

        if (empty !== 1'b1) begin
            $display("FAIL: FIFO should be empty");
            $fatal(1);
        end

        $display("PASS: Basic write and read");

        // --------------------------------------
        // TEST 2: Fill FIFO completely
        // --------------------------------------

        for (i = 0; i < 16; i = i + 1)
            fifo_write(i);

        #1;

        if (full !== 1'b1 || level !== 16) begin
            $display("FAIL: FIFO full condition");
            $fatal(1);
        end

        $display("PASS: FIFO full condition");

        // --------------------------------------
        // TEST 3: Overflow detection
        // --------------------------------------

        @(negedge clk);

        wr_en = 1;
        din = 32'hFFFFFFFF;

        @(posedge clk);
        #1;

        if (overflow !== 1'b1) begin
            $display("FAIL: Overflow not detected");
            $fatal(1);
        end

        $display("PASS: Overflow detection");

        @(negedge clk);

        wr_en = 0;
        din = 0;

        // --------------------------------------
        // TEST 4: Read all 16 values
        // --------------------------------------

        for (i = 0; i < 16; i = i + 1)
            fifo_read(i);

        #1;

        if (empty !== 1'b1 || level !== 0) begin
            $display("FAIL: FIFO empty condition");
            $fatal(1);
        end

        $display("PASS: FIFO empty condition");
        
        // --------------------------------------
        // TEST 5: Underflow detection
        // --------------------------------------

        @(negedge clk);

        rd_en = 1;

        @(posedge clk);
        #1;

        if (underflow !== 1'b1) begin
            $display("FAIL: Underflow not detected");
            $fatal(1);
        end

        $display("PASS: Underflow detection");

        @(negedge clk);

        rd_en = 0;

        // --------------------------------------
        // TEST 6: Simultaneous read and write
        // --------------------------------------

        fifo_write(32'h11112222);

        @(negedge clk);

        wr_en = 1;
        rd_en = 1;
        din = 32'h33334444;

        @(posedge clk);
        #1;

        if (data_out_valid !== 1'b1 ||
            data_out !== 32'h11112222) begin

            $display("FAIL: Simultaneous read/write");
            $fatal(1);
        end

        if (level !== 1) begin
            $display("FAIL: Occupancy after simultaneous operation");
            $fatal(1);
        end

        $display("PASS: Simultaneous read/write");

        @(negedge clk);

        wr_en = 0;
        rd_en = 0;
        din = 0;

        // Read the newly written value
        fifo_read(32'h33334444);

        // --------------------------------------
        // Final result
        // --------------------------------------

        #10;

        $display("--------------------------------");
        $display(" ALL FIFO TESTS PASSED!");
        $display("--------------------------------");

        $finish;

    end

endmodule
