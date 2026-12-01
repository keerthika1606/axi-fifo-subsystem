
`timescale 1ns/1ps

module tb_axi_fifo_subsystem;

    parameter ADDR_WIDTH = 8;
    parameter DATA_WIDTH = 32;

    reg ACLK;
    reg ARESETn;

    reg [ADDR_WIDTH-1:0] AWADDR;
    reg AWVALID;
    wire AWREADY;

    reg [DATA_WIDTH-1:0] WDATA;
    reg [(DATA_WIDTH/8)-1:0] WSTRB;
    reg WVALID;
    wire WREADY;

    wire [1:0] BRESP;
    wire BVALID;
    reg BREADY;

    reg [ADDR_WIDTH-1:0] ARADDR;
    reg ARVALID;
    wire ARREADY;

    wire [DATA_WIDTH-1:0] RDATA;
    wire [1:0] RRESP;
    wire RVALID;
    reg RREADY;

    wire fifo_full;
    wire fifo_empty;
    wire [$clog2(16+1)-1:0] fifo_level;

    integer errors;

    localparam CTRL_ADDR   = 8'h00;
    localparam STATUS_ADDR = 8'h04;
    localparam DATA_ADDR   = 8'h08;
    localparam LEVEL_ADDR  = 8'h0C;

    localparam OKAY   = 2'b00;
    localparam SLVERR = 2'b10;

    axi_fifo_subsystem dut (
        .ACLK(ACLK),
        .ARESETN(ARESETn),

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
        .RREADY(RREADY),

        .fifo_full(fifo_full),
        .fifo_empty(fifo_empty),
        .fifo_level(fifo_level)
    );

    // 10 ns clock period
    initial begin
        ACLK = 0;
        forever #5 ACLK = ~ACLK;
    end

    // AXI write task: AW and W presented together
    task axi_write;
        input [ADDR_WIDTH-1:0] address;
        input [DATA_WIDTH-1:0] data;
        input [(DATA_WIDTH/8)-1:0] strobe;
        input [1:0] expected_resp;

        integer aw_done;
        integer w_done;
        integer timeout_count;

        begin
            aw_done = 0;
            w_done = 0;
            timeout_count = 0;

            @(negedge ACLK);
            AWADDR = address;
            WDATA = data;
            WSTRB = strobe;
            AWVALID = 1;
            WVALID = 1;

            while ((!aw_done || !w_done) && timeout_count < 30) begin
                @(posedge ACLK);
                if (AWVALID && AWREADY)
                    aw_done = 1;
                if (WVALID && WREADY)
                    w_done = 1;
                timeout_count = timeout_count + 1;

                @(negedge ACLK);
                if (aw_done) AWVALID = 0;
                if (w_done) WVALID = 0;
            end

            if (!aw_done || !w_done) begin
                $display("FAIL: Write address/data handshake timeout");
                errors = errors + 1;
                AWVALID = 0;
                WVALID = 0;
            end
            else begin
                timeout_count = 0;
                while (!BVALID && timeout_count < 30) begin
                    @(negedge ACLK);
                    timeout_count = timeout_count + 1;
                end

                if (!BVALID) begin
                    $display("FAIL: Write response timeout at address %h", address);
                    errors = errors + 1;
                end
                else if (BRESP !== expected_resp) begin
                    $display("FAIL: Write %h expected response %b, got %b",
                             address, expected_resp, BRESP);
                    errors = errors + 1;
                end
                else begin
                    $display("PASS: Write address=%h data=%h response=%b",
                             address, data, BRESP);
                end

                @(negedge ACLK);
                BREADY = 1;
                @(negedge ACLK);
                BREADY = 0;
            end
        end
    endtask

    // AXI read task
    task axi_read;
        input [ADDR_WIDTH-1:0] address;
        input [1:0] expected_resp;
        input [DATA_WIDTH-1:0] expected_data;
        input check_data;

        integer timeout_count;

        begin
            timeout_count = 0;

            @(negedge ACLK);
            ARADDR = address;
            ARVALID = 1;

            while (!ARREADY && timeout_count < 30) begin
                @(negedge ACLK);
                timeout_count = timeout_count + 1;
            end

            if (!ARREADY) begin
                $display("FAIL: Read address handshake timeout at %h", address);
                errors = errors + 1;
                ARVALID = 0;
            end
            else begin
                @(posedge ACLK);
                @(negedge ACLK);
                ARVALID = 0;

                timeout_count = 0;
                while (!RVALID && timeout_count < 30) begin
                    @(negedge ACLK);
                    timeout_count = timeout_count + 1;
                end

                if (!RVALID) begin
                    $display("FAIL: Read response timeout at %h", address);
                    errors = errors + 1;
                end
                else begin
                    if (RRESP !== expected_resp) begin
                        $display("FAIL: Read %h expected response %b, got %b",
                                 address, expected_resp, RRESP);
                        errors = errors + 1;
                    end
                    else if (check_data && RDATA !== expected_data) begin
                        $display("FAIL: Read %h expected data %h, got %h",
                                 address, expected_data, RDATA);
                        errors = errors + 1;
                    end
                    else begin
                        $display("PASS: Read address=%h data=%h response=%b",
                                 address, RDATA, RRESP);
                    end
                end

                @(negedge ACLK);
                RREADY = 1;
                @(negedge ACLK);
                RREADY = 0;
            end
        end
    endtask

    initial begin
        errors = 0;

        ARESETn = 0;
        AWADDR = 0;
        AWVALID = 0;
        WDATA = 0;
        WSTRB = 0;
        WVALID = 0;
        BREADY = 0;
        ARADDR = 0;
        ARVALID = 0;
        RREADY = 0;

        $dumpfile("sim/axi_fifo_subsystem.vcd");
        $dumpvars(0, tb_axi_fifo_subsystem);

        repeat (3) @(negedge ACLK);
        ARESETn = 1;
        repeat (2) @(negedge ACLK);

        $display("\n===== AXI FIFO SUBSYSTEM TEST =====");

        // Enable FIFO
        axi_write(CTRL_ADDR, 32'h00000001, 4'b1111, OKAY);

        // Write two FIFO words
        axi_write(DATA_ADDR, 32'hAABBCCDD, 4'b1111, OKAY);
        axi_write(DATA_ADDR, 32'h12345678, 4'b1111, OKAY);

        // Check occupancy
        axi_read(LEVEL_ADDR, OKAY, 32'd2, 1);

        // Read FIFO in order
        axi_read(DATA_ADDR, OKAY, 32'hAABBCCDD, 1);
        axi_read(DATA_ADDR, OKAY, 32'h12345678, 1);

        // FIFO should now be empty
        axi_read(LEVEL_ADDR, OKAY, 32'd0, 1);
        axi_read(STATUS_ADDR, OKAY, 32'h00000002, 1);

        // Reading empty FIFO should return SLVERR
        axi_read(DATA_ADDR, SLVERR, 32'd0, 0);

        // Partial DATA write should return SLVERR
        axi_write(DATA_ADDR, 32'hDEADBEEF, 4'b0011, SLVERR);

        // Disable FIFO
        axi_write(CTRL_ADDR, 32'h00000000, 4'b1111, OKAY);

        // DATA write while disabled should fail
        axi_write(DATA_ADDR, 32'hCAFEBABE, 4'b1111, SLVERR);

        // Invalid address should fail
        axi_read(8'h20, SLVERR, 32'd0, 0);

        $display("\n===== TEST SUMMARY =====");
        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TEST FAILED: %0d errors", errors);

        $finish;
    end

endmodule
