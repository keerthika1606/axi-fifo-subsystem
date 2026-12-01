
`timescale 1ns/1ps

module tb_axi_lite_slave;

    // Clock and reset
    reg ACLK;
    reg ARESETN;

    // Write address channel
    reg [7:0] AWADDR;
    reg AWVALID;
    wire AWREADY;

    // Write data channel
    reg [31:0] WDATA;
    reg [3:0] WSTRB;
    reg WVALID;
    wire WREADY;

    // Write response channel
    wire [1:0] BRESP;
    wire BVALID;
    reg BREADY;

    // Read address channel
    reg [7:0] ARADDR;
    reg ARVALID;
    wire ARREADY;

    // Read data channel
    wire [31:0] RDATA;
    wire [1:0] RRESP;
    wire RVALID;
    reg RREADY;

    // DUT
    axi_lite_slave dut (
        .ACLK(ACLK),
        .ARESETN(ARESETN),

        .AWADDR(AWADDR),
        .AWVALID(AWVALID),
        .AWREADY(AWREADY),

        .WDATA(WDATA),
        .WSTRB(WSTRB),
        .WVALID(WVALID),
        .WREADY(WREADY),

        .BRESP(BRESP),
        .BVALID(BVALID),
        .BREADY(BREADY),

        .ARADDR(ARADDR),
        .ARVALID(ARVALID),
        .ARREADY(ARREADY),

        .RDATA(RDATA),
        .RRESP(RRESP),
        .RVALID(RVALID),
        .RREADY(RREADY)
    );

    // Clock generation: 10 ns period
    always #5 ACLK = ~ACLK;

    // ------------------------------------------------
    // AXI WRITE TASK
    // Supports independent AW and W arrival.
    // ------------------------------------------------
    task automatic axi_write(
        input [7:0] addr,
        input [31:0] data,
        input [3:0] strb,
        input integer aw_first
    );
    begin

        if (aw_first != 0) begin

            // Send address first
            @(negedge ACLK);
            AWADDR  = addr;
            AWVALID = 1;

            do @(posedge ACLK);
            while (!AWREADY);

            @(negedge ACLK);
            AWVALID = 0;

            // Deliberately delay write data
            repeat (2) @(negedge ACLK);

            WDATA  = data;
            WSTRB  = strb;
            WVALID = 1;

            do @(posedge ACLK);
            while (!WREADY);

            @(negedge ACLK);
            WVALID = 0;

        end
        else begin

            // Send data first
            @(negedge ACLK);
            WDATA  = data;
            WSTRB  = strb;
            WVALID = 1;

            do @(posedge ACLK);
            while (!WREADY);

            @(negedge ACLK);
            WVALID = 0;

            // Deliberately delay address
            repeat (2) @(negedge ACLK);

            AWADDR  = addr;
            AWVALID = 1;

            do @(posedge ACLK);
            while (!AWREADY);

            @(negedge ACLK);
            AWVALID = 0;

        end

        // Wait for write response
        wait (BVALID == 1'b1);

        // Check response backpressure
        repeat (2) begin
            @(posedge ACLK);
            if (BVALID !== 1'b1)
                $fatal(1, "FAIL: BVALID dropped before BREADY");
        end

        if (BRESP !== 2'b00)
            $fatal(1, "FAIL: Incorrect write response");

        // Accept write response
        @(negedge ACLK);
        BREADY = 1;

        @(posedge ACLK);

        @(negedge ACLK);
        BREADY = 0;

        $display("PASS: AXI write transaction at address %h", addr);

    end
    endtask

    // ------------------------------------------------
    // AXI READ TASK
    // ------------------------------------------------
    task automatic axi_read(
        input [7:0] addr,
        input [31:0] expected
    );
    begin

        @(negedge ACLK);
        ARADDR  = addr;
        ARVALID = 1;

        do @(posedge ACLK);
        while (!ARREADY);

        @(negedge ACLK);
        ARVALID = 0;

        // Wait for read response
        wait (RVALID == 1'b1);

        #1;

        if (RDATA !== expected) begin
            $display("Expected: %h", expected);
            $display("Received: %h", RDATA);
            $fatal(1, "FAIL: Read data mismatch");
        end

        if (RRESP !== 2'b00)
            $fatal(1, "FAIL: Incorrect read response");

        // Hold RREADY low to test backpressure
        repeat (2) begin
            @(posedge ACLK);

            if (RVALID !== 1'b1 || RDATA !== expected)
                $fatal(1, "FAIL: Read response not held correctly");
        end

        // Accept read response
        @(negedge ACLK);
        RREADY = 1;

        @(posedge ACLK);

        @(negedge ACLK);
        RREADY = 0;

        $display("PASS: AXI read address %h, data %h",
                 addr, RDATA);

    end
    endtask

    // ------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------
    initial begin

        ACLK = 0;
        ARESETN = 0;

        AWADDR = 0;
        AWVALID = 0;

        WDATA = 0;
        WSTRB = 0;
        WVALID = 0;

        BREADY = 0;

        ARADDR = 0;
        ARVALID = 0;

        RREADY = 0;

        $dumpfile("sim/axi_lite_wave.vcd");
        $dumpvars(0, tb_axi_lite_slave);

        // Apply reset
        repeat (3) @(posedge ACLK);

        @(negedge ACLK);
        ARESETN = 1;

        $display("--------------------------------");
        $display(" AXI4-LITE TEST STARTED");
        $display("--------------------------------");

        // Test 1: AW arrives before W
        axi_write(8'h00, 32'hAABBCCDD, 4'b1111, 1);

        // Test 2: Read back CTRL register
        axi_read(8'h00, 32'hAABBCCDD);

        // Test 3: W arrives before AW
        axi_write(8'h08, 32'h12345678, 4'b1111, 0);

        // Test 4: Read back DATA register
        axi_read(8'h08, 32'h12345678);

        // Test 5: Partial byte write to CTRL
        axi_write(8'h00, 32'h11223344, 4'b0101, 1);

        // Expected: AA22CC44
        axi_read(8'h00, 32'hAA22CC44);

        // Test 6: Read STATUS placeholder
        axi_read(8'h04, 32'h00000000);

        // Test 7: Read LEVEL placeholder
        axi_read(8'h0C, 32'h00000000);

        $display("--------------------------------");
        $display(" ALL AXI4-LITE TESTS PASSED!");
        $display("--------------------------------");

        $finish;

    end

endmodule
