`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/07/2024 08:48:15 PM
// Design Name: 
// Module Name: sd_card_top
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module sd_card_top(
        input clk,
        input rst,
        output [7:0] LED,
        input [3:0] sw_in,
        output sd_clk,
        output sd_cs,
        input sd_miso,
        output sd_mosi
    );


wire w_clk;
wire w_locked;
wire w_clock_wait;

reg w_reset;

wire ow_ready;
wire [7:0] ow_out_byte;
wire ow_block_ready;
wire ow_crc_pass;
reg read_block, block_read;
wire w_fifo_empty;
wire w_fifo_full;
wire w_read_byte;
reg r_read_byte;
reg r_block_copied;
reg [9:0] read_counter;
reg [8:0] r_ram_addr;
wire [7:0] w_ram_data;
wire [8:0] w_ram_addr;


assign LED[0] = w_locked;
assign LED[1] = ow_ready;
assign LED[2] = ow_block_ready;
assign LED[3] = ow_crc_pass;
assign LED[4] = r_block_copied;
assign LED[5] = rst;
assign LED[6] = 0;
assign LED[7] = ~sw_in[0];

clk_wiz_0 clk_wiz(
    .reset(rst),
    .clk_in1(clk),
    .clk_out1(w_clk),
    .locked(w_locked)
);

localparam ADDR = 32'h0000000000000800;


sd_card  sd_card_inst (
    .iw_clk(w_clk),
    .iw_fifo_clk(w_clk),
    .iw_rst(~sw_in[0]),
    .iw_block(ADDR),
    .iw_read(read_block),
    .iw_pull_byte(r_read_byte),
    .ow_ready(ow_ready),
    .ow_out_byte(ow_out_byte),
    .ow_block_ready(ow_block_ready),
    .ow_crc_pass(ow_crc_pass),
    .ow_fifo_empty(w_fifo_empty),
    .ow_fifo_full(w_fifo_full),
    .iw_miso(sd_miso),
    .ow_mosi(sd_mosi),
    .ow_sclk(sd_clk),
    .ow_cs(sd_cs)
);

vio_0 vio_inst(
    .clk(w_clk),
    .probe_out0(w_ram_addr),
    .probe_in0(w_ram_data)
);

blk_mem_gen_0 bram(
    .addra(read_counter[8:0]),
    .clka(w_clk),
    .dina(ow_out_byte),
    //.douta(w_ram_data),
    .wea(r_read_byte),
    .clkb(w_clk),
    .addrb(w_ram_addr),
    .doutb(w_ram_data)
);

always @(posedge w_clk) begin
    if (~w_locked | rst) begin
        read_block <= 0;
        block_read <= 0;

        r_block_copied <= 0;
        read_counter <= -1;
    end else if (ow_ready) begin
        if (~block_read) begin
            block_read <= 1;
            read_block <= 1;
        end else begin
            read_block <= 0;
        end

        if (ow_block_ready & ~r_block_copied) begin
            r_read_byte <= 1;
            read_counter <= read_counter + 1;

            if(read_counter == 511) begin
                r_block_copied <= 1;
                r_read_byte <= 0;
            end
        end
    end
end


endmodule
