`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Author: Andrew Hunt
// Create Date: 05/07/2024
// Design Name: CRC Calculator for SD
// Module Name: crc_sd
// Project Name: SD Card Reader
// Description: Calculate the CRC code for data coming from an SD card
// 
//////////////////////////////////////////////////////////////////////////////////


module crc_sd(
    iw_inbit,
    iw_inpoly,
    ow_poly
    );

input iw_inbit;
input [15:0] iw_inpoly;
output [15:0] ow_poly;

reg [15:0] r_poly;

assign ow_poly = r_poly;

/*
    The polynomial for an SD card is x^16 + x^12 + x^5 + x^0 or 10001000000100001
*/

always @(*) begin
    r_poly[15:13] = iw_inpoly[14:12];
    r_poly[12] = iw_inpoly[15] ^ iw_inpoly[11] ^ iw_inbit;
    r_poly[11:6] = iw_inpoly[10:5];
    r_poly[5] = iw_inpoly[15] ^ iw_inpoly[4] ^ iw_inbit;
    r_poly[4:1] = iw_inpoly[3:0];
    r_poly[0] = iw_inpoly[15] ^ iw_inbit;
end

endmodule
