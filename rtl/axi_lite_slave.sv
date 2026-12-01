
`timescale 1ns/1ps

module axi_lite_slave #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 32,
    parameter LEVEL_WIDTH = 5
)(
    input wire ACLK,
    input wire ARESETN,

    // AXI write address channel
    input wire [ADDR_WIDTH-1:0] AWADDR,
    input wire AWVALID,
    output wire AWREADY,

    // AXI write data channel
    input wire [DATA_WIDTH-1:0] WDATA,
    input wire [DATA_WIDTH/8-1:0] WSTRB,
    input wire WVALID,
    output wire WREADY,

    // AXI write response channel
    output wire [1:0] BRESP,
    output wire BVALID,
    input wire BREADY,

    // AXI read address channel
    input wire [ADDR_WIDTH-1:0] ARADDR,
    input wire ARVALID,
    output wire ARREADY,

    // AXI read data channel
    output reg [DATA_WIDTH-1:0] RDATA,
    output wire [1:0] RRESP,
    output wire RVALID,
    input wire RREADY,

    // FIFO interface
    output wire fifo_wr_en,
    output wire [DATA_WIDTH-1:0] fifo_din,
    input wire fifo_full,

    output wire fifo_rd_en,
    input wire [DATA_WIDTH-1:0] fifo_dout,
    input wire fifo_data_valid,
    input wire fifo_empty,

    input wire fifo_overflow,
    input wire fifo_underflow,
    input wire [LEVEL_WIDTH-1:0] fifo_level
);

    localparam [ADDR_WIDTH-1:0] ADDR_CTRL   = 8'h00;
    localparam [ADDR_WIDTH-1:0] ADDR_STATUS = 8'h04;
    localparam [ADDR_WIDTH-1:0] ADDR_DATA   = 8'h08;
    localparam [ADDR_WIDTH-1:0] ADDR_LEVEL  = 8'h0C;

    localparam [1:0] RESP_OKAY   = 2'b00;
    localparam [1:0] RESP_SLVERR = 2'b10;

    // Control register
    reg [DATA_WIDTH-1:0] ctrl_reg;

    // FIFO write channel buffers
    reg [ADDR_WIDTH-1:0] awaddr_reg;
    reg [DATA_WIDTH-1:0] wdata_reg;
    reg [DATA_WIDTH/8-1:0] wstrb_reg;

    reg aw_captured;
    reg w_captured;

    // Write response registers
    reg bvalid_reg;
    reg [1:0] bresp_reg;

    // Read response registers
    reg rvalid_reg;
    reg [1:0] rresp_reg;

    // Read state machine
    localparam [1:0] RD_IDLE  = 2'b00;
    localparam [1:0] RD_ISSUE = 2'b01;
    localparam [1:0] RD_WAIT  = 2'b10;

    reg [1:0] rd_state;
  

    integer i;

    // AXI write handshakes
    assign AWREADY = !aw_captured && !bvalid_reg;
    assign WREADY  = !w_captured && !bvalid_reg;

    assign BVALID = bvalid_reg;
    assign BRESP  = bresp_reg;

    // AXI read handshakes
    assign ARREADY = (rd_state == RD_IDLE) && !rvalid_reg;

    assign RVALID = rvalid_reg;
    assign RRESP  = rresp_reg;

    // FIFO write interface
    assign fifo_din = wdata_reg;

    assign fifo_wr_en =
        aw_captured &&
        w_captured &&
        !bvalid_reg &&
        (awaddr_reg == ADDR_DATA) &&
        ctrl_reg[0] &&
        !fifo_full &&
        (&wstrb_reg);

    // FIFO read interface
    assign fifo_rd_en = (rd_state == RD_ISSUE);

    // ------------------------------------------------
    // AXI WRITE CHANNEL
    // ------------------------------------------------

    always @(posedge ACLK) begin
        if (!ARESETN) begin
            awaddr_reg  <= 0;
            wdata_reg   <= 0;
            wstrb_reg   <= 0;

            aw_captured <= 0;
            w_captured  <= 0;

            bvalid_reg  <= 0;
            bresp_reg   <= RESP_OKAY;

            ctrl_reg    <= 0;
        end
        else begin

            // Capture address independently
            if (AWVALID && AWREADY) begin
                awaddr_reg  <= AWADDR;
                aw_captured <= 1;
            end

            // Capture data independently
            if (WVALID && WREADY) begin
                wdata_reg   <= WDATA;
                wstrb_reg   <= WSTRB;
                w_captured  <= 1;
            end

            // Execute after both channels arrive
            if (aw_captured && w_captured && !bvalid_reg) begin

                case (awaddr_reg)

                    ADDR_CTRL: begin
                        for (i = 0; i < DATA_WIDTH/8; i = i + 1) begin
                            if (wstrb_reg[i])
                                ctrl_reg[i*8 +: 8] <=
                                    wdata_reg[i*8 +: 8];
                        end

                        bresp_reg <= RESP_OKAY;
                    end

                    ADDR_DATA: begin
                        if (!ctrl_reg[0] ||
                            fifo_full ||
                            (wstrb_reg != {DATA_WIDTH/8{1'b1}}))
                            bresp_reg <= RESP_SLVERR;
                        else
                            bresp_reg <= RESP_OKAY;
                    end

                    default: begin
                        bresp_reg <= RESP_SLVERR;
                    end

                endcase

                bvalid_reg <= 1;
            end

            // Complete write response
            if (bvalid_reg && BREADY) begin
                bvalid_reg  <= 0;
                aw_captured <= 0;
                w_captured  <= 0;
            end
        end
    end

    // ------------------------------------------------
    // AXI READ CHANNEL
    // ------------------------------------------------

    always @(posedge ACLK) begin
        if (!ARESETN) begin
            RDATA      <= 0;
            rvalid_reg <= 0;
            rresp_reg  <= RESP_OKAY;

            rd_state   <= RD_IDLE;
           
        end
        else begin

            // Accept a read address
            if (ARVALID && ARREADY) begin

                case (ARADDR)

                    ADDR_CTRL: begin
                        RDATA      <= ctrl_reg;
                        rresp_reg  <= RESP_OKAY;
                        rvalid_reg <= 1;
                    end

                    ADDR_STATUS: begin
                        RDATA <= {
                            {(DATA_WIDTH-4){1'b0}},
                            fifo_underflow,
                            fifo_overflow,
                            fifo_empty,
                            fifo_full
                        };

                        rresp_reg  <= RESP_OKAY;
                        rvalid_reg <= 1;
                    end

                    ADDR_LEVEL: begin
                        RDATA <= {{(DATA_WIDTH-LEVEL_WIDTH){1'b0}},
                                  fifo_level};

                        rresp_reg  <= RESP_OKAY;
                        rvalid_reg <= 1;
                    end

                    ADDR_DATA: begin
                        if (!ctrl_reg[0] || fifo_empty) begin
                            RDATA      <= 0;
                            rresp_reg  <= RESP_SLVERR;
                            rvalid_reg <= 1;
                        end
                        else begin
                            rd_state <= RD_ISSUE;
                        end
                    end

                    default: begin
                        RDATA      <= 0;
                        rresp_reg  <= RESP_SLVERR;
                        rvalid_reg <= 1;
                    end

                endcase
            end

            // Issue synchronous FIFO read
            else if (rd_state == RD_ISSUE) begin
                rd_state <= RD_WAIT;
            end

            // Capture FIFO data after its read latency
            else if (rd_state == RD_WAIT && fifo_data_valid) begin
                RDATA      <= fifo_dout;
                rresp_reg  <= RESP_OKAY;
                rvalid_reg <= 1;
                rd_state   <= RD_IDLE;
            end

            // Hold response until accepted
            if (rvalid_reg && RREADY)
                rvalid_reg <= 0;

        end
    end

endmodule
