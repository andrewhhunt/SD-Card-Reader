`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Author: Andrew Hunt
// Create Date: 06/05/2024
// Design Name: Modular CRC
// Module Name: modular_crc
// Project Name: SD Card reader
// Description: First In First Out buffer.
//              DATA_SZ sets the data width, ARRY_SZ sets the array size
//              The polynomial excludes the 1 in the LSB of the actual polynomial
// 
//////////////////////////////////////////////////////////////////////////////////

/*
    Based on a CRC check with poly = 100111, message = 10010011
    + D5 D4 D3 + D2 + D1

    x^5 + x^2 + x + 1
*/


module modular_crc
    #(
        parameter WIDTH = 5,
        parameter POLY = 5'b10011
    )
    (
        iw_clk,
        iw_clk_en,
        iw_rst,
        iw_inbit,
        ow_poly
    );

input iw_clk;
input iw_clk_en;
input iw_rst;
input iw_inbit;
output [WIDTH-1:0] ow_poly;

wire[WIDTH-1:0] pe_in, pe_out;

assign ow_poly = pe_out;

genvar gi;

generate
    // Create enough PEs for this CRC polynomial
    for (gi = 0; gi < WIDTH; gi = gi + 1) begin : crc_pe
        lsfr_pe pe_i(
            .iw_clk(iw_clk),
            .iw_clk_en(iw_clk_en),
            .iw_rst(iw_rst),
            .iw_in(pe_in[gi]),
            .ow_out(pe_out[gi])
        );
    end

    // Connect the wires between each PE
    assign pe_in[0] = iw_inbit ^ pe_out[WIDTH-1];

    for (gi = 0; gi < WIDTH-1; gi = gi + 1) begin : ConnectPorts
        if(POLY[gi]) begin
            assign pe_in[gi+1] = pe_out[gi] ^ (iw_inbit ^ pe_out[WIDTH-1]);
        end else begin
            assign pe_in[gi+1] = pe_out[gi];
        end
    end

endgenerate

endmodule


// A processing element for an LSFR
module lsfr_pe(
    iw_clk,
    iw_clk_en,
    iw_rst,
    iw_in,
    ow_out
);

input iw_clk;
input iw_clk_en;
input iw_rst;
input iw_in;
output ow_out;

reg r_data;

assign ow_out = r_data;

always @(posedge iw_clk) begin
    if (iw_rst) begin
        r_data <= 0;
    end else begin
        if (iw_clk_en) r_data <= iw_in;
    end
    
end

endmodule