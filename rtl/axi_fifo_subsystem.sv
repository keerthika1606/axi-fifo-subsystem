`timescale 1ns/1ps
module axi_fifo_subsystem #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 32,
    parameter FIFO_DEPTH = 16
)(
    input wire ACLK,
    input wire ARESETN,

    // AXI write address
    input wire [ADDR_WIDTH-1:0] AWADDR,
    input wire AWVALID,
    output wire AWREADY,

    // AXI write data
    input wire [DATA_WIDTH-1:0] WDATA,
    input wire [DATA_WIDTH/8-1:0] WSTRB,
    input wire WVALID,
    output wire WREADY,

    // AXI write response
    output wire [1:0] BRESP,
    output wire BVALID,
    input wire BREADY,

    // AXI read address
    input wire [ADDR_WIDTH-1:0] ARADDR,
    input wire ARVALID,
    output wire ARREADY,

    // AXI read data
    output wire [DATA_WIDTH-1:0] RDATA,
    output wire [1:0] RRESP,
    output wire RVALID,
    input wire RREADY,

    // FIFO monitoring
    output wire fifo_full,
    output wire fifo_empty,
    output wire [$clog2(FIFO_DEPTH+1)-1:0] fifo_level
);

    localparam LEVEL_WIDTH = $clog2(FIFO_DEPTH+1);

    // Internal FIFO signals
    wire fifo_wr_en;
    wire fifo_rd_en;

    wire [DATA_WIDTH-1:0] fifo_din;
    wire [DATA_WIDTH-1:0] fifo_dout;

    wire fifo_overflow;
    wire fifo_underflow;
    wire fifo_data_valid;

    // AXI4-Lite slave
    axi_lite_slave #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .LEVEL_WIDTH(LEVEL_WIDTH)
    ) u_axi_lite_slave (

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
        .RREADY(RREADY),

        .fifo_wr_en(fifo_wr_en),
        .fifo_din(fifo_din),
        .fifo_full(fifo_full),

        .fifo_rd_en(fifo_rd_en),
        .fifo_dout(fifo_dout),
        .fifo_data_valid(fifo_data_valid),
        .fifo_empty(fifo_empty),

        .fifo_overflow(fifo_overflow),
        .fifo_underflow(fifo_underflow),
        .fifo_level(fifo_level)
    );

    // Synchronous FIFO
    sync_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(FIFO_DEPTH)
    ) u_sync_fifo (

        .clk(ACLK),
        .rst_n(ARESETN),

        .wr_en(fifo_wr_en),
        .din(fifo_din),

        .rd_en(fifo_rd_en),

        .full(fifo_full),
        .empty(fifo_empty),

        .overflow(fifo_overflow),
        .underflow(fifo_underflow),

        .data_out(fifo_dout),
        .data_out_valid(fifo_data_valid),

        .level(fifo_level)
    );

endmodule
