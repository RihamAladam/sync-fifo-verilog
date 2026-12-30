`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// sync_fifo.v
// Parameterized synchronous FIFO (single clock).
//   - WIDTH : data width in bits
//   - DEPTH : number of entries, must be a power of 2 (2, 4, 8, 16, ...)
// Full/empty detection uses pointers with one extra MSB:
//   empty : pointers fully equal
//   full  : MSBs differ, all lower bits equal (write pointer is one lap ahead)
// Writes when full and reads when empty are ignored (overflow/underflow safe).
// Read data is registered: rdata is valid one cycle after an accepted read.
// Reset: synchronous, active-high.
// -----------------------------------------------------------------------------
module sync_fifo #(
    parameter WIDTH = 8,
    parameter DEPTH = 16
)(
    input  wire                     clk,
    input  wire                     rst,
    input  wire                     wr_en,
    input  wire [WIDTH-1:0]         wdata,
    input  wire                     rd_en,
    output reg  [WIDTH-1:0]         rdata,
    output wire                     full,
    output wire                     empty,
    output wire [$clog2(DEPTH):0]   count
);
    localparam AW = $clog2(DEPTH);            // address width

    // synthesis translate_off
    initial begin
        if (DEPTH < 2 || (1 << AW) != DEPTH) begin
            $display("ERROR: sync_fifo DEPTH=%0d must be a power of 2 (>= 2)", DEPTH);
            $finish;
        end
    end
    // synthesis translate_on

    reg [WIDTH-1:0] mem [0:DEPTH-1];          // storage
    reg [AW:0]      wr_ptr, rd_ptr;           // one extra bit for full/empty

    wire do_write = wr_en && !full;           // accepted write
    wire do_read  = rd_en && !empty;          // accepted read

    assign empty = (wr_ptr == rd_ptr);
    assign full  = (wr_ptr[AW] != rd_ptr[AW]) &&
                   (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);
    assign count = wr_ptr - rd_ptr;           // wraps correctly in AW+1 bits

    always @(posedge clk) begin
        if (rst) begin
            wr_ptr <= {(AW+1){1'b0}};
            rd_ptr <= {(AW+1){1'b0}};
            rdata  <= {WIDTH{1'b0}};
        end else begin
            if (do_write) begin
                mem[wr_ptr[AW-1:0]] <= wdata;
                wr_ptr              <= wr_ptr + 1'b1;
            end
            if (do_read) begin
                rdata  <= mem[rd_ptr[AW-1:0]];
                rd_ptr <= rd_ptr + 1'b1;
            end
        end
    end

endmodule
