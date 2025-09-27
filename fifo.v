`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Author: Andrew Hunt
// Create Date: 06/04/2024
// Design Name: FIFO
// Module Name: fifo
// Project Name: SD Card reader
// Description: First In First Out buffer.
//              DATA_SZ sets the data width, ARRY_SZ sets the array size
// 
//////////////////////////////////////////////////////////////////////////////////


module fifo
#(
    parameter DATA_SZ = 8,  // Number of bits for the data width
    parameter ARRY_SZ = 4   // Number of bits for the size of the array
)
(
    iw_in_clk,
    iw_out_clk,
    iw_rst,

    iw_in_byte_ready,
    iw_in_byte,


    iw_byte_read,
    ow_out_byte,

    ow_fifo_empty,
    ow_fifo_full
    );

input iw_in_clk;
input iw_out_clk;
input iw_rst;

input iw_in_byte_ready;
input [DATA_SZ-1:0] iw_in_byte;

input iw_byte_read;
output [DATA_SZ-1:0] ow_out_byte;

output ow_fifo_empty;
output ow_fifo_full;

reg [DATA_SZ-1:0] r_data [(1 << ARRY_SZ)-1:0];
reg [ARRY_SZ:0] r_start_ptr;
reg [ARRY_SZ:0] r_end_ptr;

integer i;
// When the pointers have the same value, the circular queue is empty
assign ow_fifo_empty = (r_start_ptr == r_end_ptr) ? 1 : 0;
// When the pointers have the same value but different MSB, then the circular queue is full
assign ow_fifo_full = (r_start_ptr[ARRY_SZ-1:0]  == r_end_ptr[ARRY_SZ-1:0]) & (r_start_ptr[ARRY_SZ] != r_end_ptr[ARRY_SZ]) ? 1 : 0;
assign ow_out_byte = r_data[r_start_ptr[ARRY_SZ-1:0]];

always @(posedge iw_in_clk) begin
    if (iw_rst) begin
        // Clear out the queue
        for (i = 0; i < (1 << ARRY_SZ); i = i + 1) begin
            r_data[i] <= 0;
        end

        r_start_ptr <= 0;
        r_end_ptr <= 0;
    end else begin
        if (iw_in_byte_ready & ~ow_fifo_full) begin
            // Queue is not full, write the incoming byte and increment the end pointer
            r_data[r_end_ptr[ARRY_SZ-1:0]] <= iw_in_byte;
            r_end_ptr <= r_end_ptr + 1;
        end
    end
end

always @(posedge iw_out_clk) begin
    if (iw_byte_read & ~ow_fifo_empty) begin
        // Queue is not empty, clear out this entry and increment the start pointer
        r_data[r_start_ptr[ARRY_SZ-1:0]] <= 0;
        r_start_ptr <= r_start_ptr + 1;
    end
end

endmodule
