`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Author: Andrew Hunt
// Create Date: 05/07/2024
// Design Name: SPI Module
// Module Name: spi
// Project Name: SD Card Reader
// Description: Transmit and receive data over SPI
// 
//////////////////////////////////////////////////////////////////////////////////

// Input clock needs to be twice what your transmit speed needs to be
// DOWNCLOCK parameter can go up to 255 to scale the clock down
// When slow is enabled, sclk will be slowed down to the scaled value set by DOWNCLOCK
// Useful for when something needs to run at a slower speed to initialize

module spi
#(
    parameter DOWNCLOCK = 100
)
(
// Module controls
iw_clk,
iw_rst,
iw_slow,

// Input data
iw_data,
iw_data_valid,

// Output data
ow_data,
ow_data_valid,

// SPI signals
iw_miso,
ow_mosi,
ow_sclk
);

input iw_clk;
input iw_rst;
input iw_slow;

input [7:0] iw_data;
input iw_data_valid;

output [7:0] ow_data;
output ow_data_valid;

input iw_miso;
output ow_mosi, ow_sclk;

// SPI State Machine states
localparam SPI_IDLE = 0;
localparam SPI_XMIT = 1;
localparam SPI_DONE = 2;

reg [7:0] r_xmit_data, r_xmit_data_next, r_recv_data, r_recv_data_next;
reg [7:0] r_dnclk_count;
reg [2:0] r_bit_count, r_bit_count_next;
reg r_data_out_valid, r_data_out_valid_next, r_xmit;

reg[1:0] sm_state, sm_state_next;

reg r_mosi, r_sclk;

// Output wires
assign ow_sclk = r_sclk;
assign ow_mosi = r_mosi;
assign ow_data = r_data_out_valid ? r_recv_data : 0;
assign ow_data_valid = r_data_out_valid;

// SPI Sequential block
always @(posedge iw_clk) begin
if (iw_rst) begin
    // Reset everything
    sm_state <= SPI_IDLE;
    
    r_xmit_data <= 0;
    r_recv_data <= 0;
    r_data_out_valid <= 0;
    r_sclk <= 0;
    
    r_dnclk_count <= 0;
    r_bit_count <=0;
end else begin
    if (iw_slow) begin
        // Slow down sclk to the desired speed
        if (r_dnclk_count == DOWNCLOCK) begin
            r_dnclk_count <= 0;
        end else begin
            r_dnclk_count <= r_dnclk_count + 1;
        end
    end else begin
        // Run sclk at half the speed of the input clock
        if (r_dnclk_count > 0) r_dnclk_count <= 0;
        else r_dnclk_count <= 1;
    end
    
    if (r_dnclk_count == 0) begin
        // If transmitting, allow sclk to run
        if (r_xmit) begin
            // Set sclk high
            r_sclk <= 1;
        end

        // Update the registers to the values from the state machine
        sm_state <= sm_state_next;
        r_xmit_data <= r_xmit_data_next;
        r_bit_count <= r_bit_count_next;
        r_recv_data <= r_recv_data_next;
        r_data_out_valid <= r_data_out_valid_next;
    end else begin
        // Reset the clock and set cs for the next clock cycle
        r_sclk <= 0;
    end
    
end
end

// Combinational FSM
always @(*) begin
case (sm_state)
    SPI_IDLE: begin
        if (iw_data_valid) begin
            // Data is valid, go to the transmit state
            sm_state_next = SPI_XMIT;

            r_bit_count_next = 0;
            r_xmit_data_next = iw_data;
            r_xmit = 0;
            r_recv_data_next = 0;
            r_data_out_valid_next = 0;

            r_mosi = 1;
        end else begin
            // No valid data yet, keep idling
            sm_state_next = SPI_IDLE;

            r_bit_count_next = 0;
            r_xmit_data_next = 0;
            r_xmit = 0;
            r_recv_data_next = r_recv_data;
            r_data_out_valid_next = 1;

            r_mosi = 1;
        end
    end

    SPI_XMIT: begin
        // Transmit 8 bits
        if (r_bit_count == 7) begin
            // This is the 8th bit, transmit and then go to the done state
            sm_state_next = SPI_DONE;

            r_bit_count_next = 0;
            r_xmit_data_next = 0;
            r_xmit = 1;
            r_recv_data_next = {r_recv_data[6:0], iw_miso};
            r_data_out_valid_next = 0;

            r_mosi = r_xmit_data[7];
        end else begin
            // Keep transmitting bits
            sm_state_next = SPI_XMIT;

            r_bit_count_next = r_bit_count + 1;
            r_xmit_data_next = {r_xmit_data[6:0], 1'b1};
            r_xmit = 1;
            r_recv_data_next = {r_recv_data[6:0], iw_miso};
            r_data_out_valid_next = 0;

            r_mosi = r_xmit_data[7];
        end
    end

    SPI_DONE: begin
        // Transmission is done, set the received data to valid
        sm_state_next = SPI_IDLE;

        r_bit_count_next = 0;
        r_xmit_data_next = 0;
        r_xmit = 0;
        r_recv_data_next = r_recv_data;
        r_data_out_valid_next = 1;

        r_mosi = 1;
    end

    default: begin
        // Something has gone wrong, go back to idle
        sm_state_next = SPI_IDLE;

        r_bit_count_next = 0;
        r_xmit_data_next = 0;
        r_xmit = 0;
        r_recv_data_next = r_recv_data;
        r_data_out_valid_next = 1;

        r_mosi = 1;
    end
endcase
end


endmodule