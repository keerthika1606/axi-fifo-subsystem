
`timescale 1ns/1ps

module axi_lite_slave #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 32
)(
    input wire ACLK,
    input wire ARESETN,

    // Write address channel
    input wire [ADDR_WIDTH-1:0] AWADDR,
    input wire AWVALID,
    output wire AWREADY,

    // Write data channel
    input wire [DATA_WIDTH-1:0] WDATA,
    input wire [DATA_WIDTH/8-1:0] WSTRB,
    input wire WVALID,
    output wire WREADY,

    // Write response channel
    output wire [1:0] BRESP,
    output wire BVALID,
    input wire BREADY,

    // Read address channel
    input wire [ADDR_WIDTH-1:0] ARADDR,
    input wire ARVALID,
    output wire ARREADY,

    // Read data channel
    output reg [DATA_WIDTH-1:0] RDATA,
    output wire [1:0] RRESP,
    output wire RVALID,
    input wire RREADY
);

    // Register addresses
    localparam [ADDR_WIDTH-1:0] ADDR_CTRL   = 8'h00;
    localparam [ADDR_WIDTH-1:0] ADDR_STATUS = 8'h04;
    localparam [ADDR_WIDTH-1:0] ADDR_DATA   = 8'h08;
    localparam [ADDR_WIDTH-1:0] ADDR_LEVEL  = 8'h0C;

    // Register bank
    reg  [DATA_WIDTH-1:0] ctrl_reg;
    wire [DATA_WIDTH-1:0] status_reg;
    reg  [DATA_WIDTH-1:0] data_reg;
    wire [DATA_WIDTH-1:0] level_reg;

    // Placeholder values: connected to FIFO later
    assign status_reg = {DATA_WIDTH{1'b0}};
    assign level_reg  = {DATA_WIDTH{1'b0}};

    // Write channel buffers
    reg [ADDR_WIDTH-1:0] awaddr_reg;
    reg [DATA_WIDTH-1:0] wdata_reg;
    reg [DATA_WIDTH/8-1:0] wstrb_reg;

    reg aw_captured;
    reg w_captured;
    reg bvalid_reg;

    // Read channel response register
    reg rvalid_reg;

    // AXI write channel outputs
    assign AWREADY = !aw_captured && !bvalid_reg;
    assign WREADY  = !w_captured && !bvalid_reg;

    assign BVALID = bvalid_reg;
    assign BRESP  = 2'b00;

    // AXI read channel outputs
    assign ARREADY = !rvalid_reg;
    assign RVALID  = rvalid_reg;
    assign RRESP   = 2'b00;

    integer i;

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

            ctrl_reg    <= 0;
            data_reg    <= 0;
        end
        else begin

            // Capture write address independently
            if (AWVALID && AWREADY) begin
                awaddr_reg  <= AWADDR;
                aw_captured <= 1;
            end

            // Capture write data independently
            if (WVALID && WREADY) begin
                wdata_reg   <= WDATA;
                wstrb_reg   <= WSTRB;
                w_captured  <= 1;
            end

            // Execute transaction after both arrive
            if (aw_captured && w_captured && !bvalid_reg) begin

                case (awaddr_reg)

                    ADDR_CTRL: begin
                        for (i = 0; i < DATA_WIDTH/8; i = i + 1) begin
                            if (wstrb_reg[i])
                                ctrl_reg[i*8 +: 8] <=
                                    wdata_reg[i*8 +: 8];
                        end
                    end

                    ADDR_DATA: begin
                        for (i = 0; i < DATA_WIDTH/8; i = i + 1) begin
                            if (wstrb_reg[i])
                                data_reg[i*8 +: 8] <=
                                    wdata_reg[i*8 +: 8];
                        end
                    end

                    default: begin
                        // Unsupported address: no register update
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
        end
        else begin

            // Accept read address and select register
            if (ARVALID && ARREADY) begin

                case (ARADDR)

                    ADDR_CTRL:
                        RDATA <= ctrl_reg;

                    ADDR_STATUS:
                        RDATA <= status_reg;

                    ADDR_DATA:
                        RDATA <= data_reg;

                    ADDR_LEVEL:
                        RDATA <= level_reg;

                    default:
                        RDATA <= 0;

                endcase

                rvalid_reg <= 1;
            end

            // Complete read response
            if (rvalid_reg && RREADY)
                rvalid_reg <= 0;
        end
    end

endmodule
