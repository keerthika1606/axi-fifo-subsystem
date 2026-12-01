`timescale 1ns/1ps

module sync_fifo #(
    parameter DATA_WIDTH = 32,
    parameter DEPTH      = 16
)(
    input  wire clk,
    input  wire rst_n,

    // Write interface
    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] din,

    // Read interface
    input  wire rd_en,

    // FIFO status
    output wire full,
    output wire empty,
    output reg  overflow,
    output reg  underflow,

    // Read output
    output reg  [DATA_WIDTH-1:0] data_out,
    output reg  data_out_valid,

    // Occupancy
    output reg [$clog2(DEPTH+1)-1:0] level
);

    // Pointer and counter widths
    localparam PTR_WIDTH =
        (DEPTH <= 1) ? 1 : $clog2(DEPTH);

    // Last valid memory address
    localparam logic [PTR_WIDTH-1:0] LAST_ADDR =
        PTR_WIDTH'(DEPTH - 1);

    // Storage array
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Read and write pointers
    reg [PTR_WIDTH-1:0] wr_ptr;
    reg [PTR_WIDTH-1:0] rd_ptr;

    // Accepted-operation signals
    wire rd_fire;
    wire wr_fire;

    // FIFO status
    assign full  = (level == DEPTH);
    assign empty = (level == 0);

    // Read accepted only when FIFO contains data
    assign rd_fire = rd_en && !empty;

    // Write accepted when space exists,
    // or when a simultaneous read frees space
    assign wr_fire = wr_en && (!full || rd_fire);

    // Sequential FIFO operations
    always @(posedge clk) begin

        if (!rst_n) begin

            wr_ptr         <= 0;
            rd_ptr         <= 0;
            level          <= 0;

            data_out       <= 0;
            data_out_valid <= 0;

            overflow       <= 0;
            underflow      <= 0;

        end
        else begin

            // Default pulse signals
            overflow       <= 0;
            underflow      <= 0;
            data_out_valid <= 0;

            // Write operation
            if (wr_fire) begin

                mem[wr_ptr] <= din;

                if (wr_ptr == LAST_ADDR)
                    wr_ptr <= 0;
                else
                    wr_ptr <= wr_ptr + 1'b1;

            end

            // Read operation
                        // Read operation
            if (rd_fire) begin

                data_out       <= mem[rd_ptr];
                data_out_valid <= 1;

                if (rd_ptr == LAST_ADDR)
                    rd_ptr <= 0;
                else
                    rd_ptr <= rd_ptr + 1'b1;

            end
            // Overflow detection
            if (wr_en && !wr_fire)
                overflow <= 1;

            // Underflow detection
            if (rd_en && !rd_fire)
                underflow <= 1;

            // Occupancy update
            case ({wr_fire, rd_fire})

                2'b10: level <= level + 1'b1;

                2'b01: level <= level - 1'b1;

                // Simultaneous read and write
                2'b11: level <= level;

                default: level <= level;

            endcase

        end
    end

endmodule
