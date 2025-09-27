`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Author: Andrew Hunt
// Create Date: 05/07/2024
// Design Name: SD Card Handler
// Module Name: sd_card
// Project Name: SD Card Reader
// Description: Interface with an SD card and read it
// 
//////////////////////////////////////////////////////////////////////////////////

//! @title SD Card Reader
//! @author Andrew Hunt
module sd_card(
    // Clock and reset
    iw_clk,
    iw_fifo_clk,
    iw_rst,

    // Inputs
    iw_block,
    iw_read,
    iw_pull_byte,

    // Outputs
    ow_ready,
    ow_out_byte,
    ow_block_ready,

    // CRC
    ow_crc_pass,

    // FIFO
    ow_fifo_empty,
    ow_fifo_full,

    // SPI signals
    iw_miso,
    ow_mosi,
    ow_sclk,
    ow_cs
    );
    // Add an error wire for if things go wrong

input iw_clk;               //! SD Card clock, 40Mhz or lower suggested
input iw_fifo_clk;          //! Clock used for extracting data from the FIFO
input iw_rst;               //! Reset Signal
input [31:0] iw_block;      //! Block address
input iw_read;              //! Read a block at the supplied address
input iw_pull_byte;
output ow_ready;            //! Data output is ready
output ow_block_ready;      //! Requested block is done
output [7:0] ow_out_byte;   //! Output bye value

output ow_crc_pass;         //! CRC has passed

output ow_fifo_empty;
output ow_fifo_full;

input iw_miso;  //! SD Card MISO
output ow_mosi; //! SD Card MOSI
output ow_sclk; //! SD Card SCLK
output ow_cs;   //! SD Card CS

// CRC registers and wires
wire [15:0] w_crc_check_poly;   //! The Value of the CRC polynomial



// SPI registers and wires
reg r_spi_slow;             //! Slow down the speed of SPI
reg r_spi_tx_valid;         //! The byte to transmit is valid
reg [7:0] r_spi_tx_data;    //! Byte to be transmitted

wire w_spi_rx_valid;        //! Received byte is valid
wire [7:0] w_spi_rx_data;   //! The byte that was received

// SPI TX/RX states
localparam  SPI_IDLE    = 0; //! SPI idle state
localparam  SPI_INIT    = 1; //! SPI init state
localparam  SPI_SEND    = 2; //! SPI send state

// SPI registers
reg r_start_send;                   //! Start sending data via SPI
reg r_send_complete;                //! Transmission is complete
reg sm_send_complete_next;          //! Next value for send complete
reg [7:0] r_spi_send_byte;          //! Byte to send via SPI
reg [7:0] sm_spi_send_byte_next;    //! Next byte to send in state machine
reg [7:0] sm_spi_recv_byte_next;    //! Next byte received via SPI

spi #(100)  spi_inst (
    .iw_clk(iw_clk),
    .iw_rst(iw_rst),
    .iw_slow(r_spi_slow),
    .iw_data(r_spi_tx_data),
    .iw_data_valid(r_spi_tx_valid),
    .ow_data(w_spi_rx_data),
    .ow_data_valid(w_spi_rx_valid),
    .iw_miso(iw_miso),
    .ow_mosi(ow_mosi),
    .ow_sclk(ow_sclk)
);

// CRC Registers
reg r_crc_reset;
wire [15:0] w_crc_value;

// This is the polynomial SD Cards use
modular_crc #(16,16'b1000100000010000)  modular_crc_inst (
    .iw_clk(iw_clk),
    .iw_clk_en(ow_sclk),
    .iw_rst(r_crc_reset),
    .iw_inbit(iw_miso),
    .ow_poly(w_crc_value)
  );

// FIFO registers
reg r_fifo_in_ready;

fifo #(8, 9) fifo_inst (
    .iw_in_clk(iw_clk),
    .iw_out_clk(iw_fifo_clk),
    .iw_rst(iw_rst),
    .iw_in_byte_ready(r_fifo_in_ready),
    .iw_in_byte(w_spi_rx_data),
    .iw_byte_read(iw_pull_byte),
    .ow_out_byte(ow_out_byte),
    .ow_fifo_empty(ow_fifo_empty),
    .ow_fifo_full(ow_fifo_full)
  );

/*
    SD commands:
    bit     |   Value   |   name
    47      |   0       |   start bit
    46      |   1       |   transmission bit
    45:40   |           |   command
    39:8    |           |   argument
    7:1     |           |   CRC 7
    0       |   1       | end bit

    Response:
    7: 0
    6: parameter error
    5: address error
    4: erase sequence error
    3: com crc error
    2: illegal command
    1: erase reset
    0: idle state

    SD init:
        - Wait 10,000 clock cycles to wait 1ms
        - ASSERT cs pin wait 8 clocks
        - Send 80 clock cycles to SD card: 0xFFFF FFFF FFFF
        - Desassert CS pin
        - CMD0: Go to idle state
        - CMD8: Send interface condtion
        - CMD58: Read the OCR
        - CMD55: Next command is an application command
        - ACMD41: Send operating condition
        - CMD58: Read OCR
        - Done

*/

// SD States
localparam  START_WAIT      = 0;    //! Wait 1000ms
localparam  STARTUP         = 1;    //! Send 80 clock cycles
localparam  INIT_S_CMD0     = 2;    //! Send GO_IDLE_STATE
localparam  INIT_S_CMD8     = 4;    //! Send SEND_IF_COND
localparam  INIT_S_CMD58_1  = 6;    //! Send READ_OCR
localparam  INIT_S_CMD55    = 8;    //! Send APP_CMD
localparam  INIT_S_ACMD41   = 10;   //! Send SD_SEND_OP_COND
localparam  INIT_S_CMD58_2  = 12;   //! Send READ_OCR
localparam  WAIT_FOR_INIT   = 14;   //! 
localparam  IDLE            = 15;   //! Configured SD card idle state
localparam  READ_BYTE       = 16;   //! Read a byte via SPI
localparam  READ_BYTES      = 17;   //! Read several bytes via SPI
localparam  READ_BLOCK_S    = 18;   //! Send a read block command
localparam  READ_BLOCK_R    = 19;   //! Find block start and read block dat
localparam  READ_BLOCK_CRC  = 20;   //! Confirm block data with CRC

// SD Card commands
localparam CMD0     = 64'hFF400000000095FF; //! GO_IDLE_STATE
localparam CMD8     = 64'hFF48000001AA87FF; //! SEND_IF_COND
localparam CMD58    = 64'hFF7A0000000001FF; //! READ_OCR
localparam CMD55    = 64'hFF770000000001FF; //! APP_CMD
localparam ACMD41   = 64'hFF694000000001FF; //! SD_SEND_OP_COND
localparam CMD17    = 64'hFF510000080001FF; //! READ_SINGLE_BLOCK
localparam CMD17_1 = 16'hFF51;              //! Start of Read block command
localparam CMD17_2 = 16'h01FF;              //! End of read block command

// Return values
localparam R1_IDLE = 8'h01; //! Idle response
localparam R1_ZERO = 8'h00; //! Zero response

// SD registers
reg r_setup_complete;
assign ow_ready = r_setup_complete;

reg r_block_done;
assign ow_block_ready = r_block_done;

reg r_sd_init;                          //! SD Card has been initialized
reg r_sd_cs;                            //! CS line for SD Card
reg [16:0] r_startup_counter;           //! Counter to wait 1ms
reg [9:0] r_bytes_sent;                 //! Number of bytes sent
reg [63:0] r_sd_command;                //! Command to send to SD Card
reg [7:0] r_sd_cmd_expected_short_resp; //! Expected byte from SD command
reg [39:0] r_sd_cmd_long_resp;          //! Long response from SD command
reg [39:0] r_sd_cmd_expected_long_resp; //! Expected long response
reg [5:0] r_sd_state_success;           //! Where to go with a successful response
reg [5:0] r_sd_state_fail;              //! Where to go with a failed response
reg r_R1_found;                         //! Block read success
reg r_FE_found;                         //! Start of block found
reg r_crc_pass;                         //! CRC has passed

assign ow_cs = r_sd_cs;
assign ow_crc_pass = r_crc_pass;

// State machine registers
reg [5:0] r_sd_state;           //! SD initialization state
reg [1:0] r_spi_state;          //! SPI transmission state
reg [1:0] sm_spi_state_next;    //! next SPI state in state machine

always @(posedge iw_clk) begin: Sequential
    if (iw_rst) begin
        if (r_setup_complete) begin
            // SD card setup is already done, no need to do it again.
            // set state to whatever full speed idle state
            r_sd_state <= IDLE;
        end else begin
            r_setup_complete <= 0;
            r_block_done <= 0;
            
            // State machines
            r_sd_state <= START_WAIT;
            r_spi_state <= SPI_IDLE;

            // SD Card
            r_startup_counter <= 0;
            r_sd_command <= 0;
            r_bytes_sent <= 0;
            r_start_send <= 0;
            r_sd_cs <= 1;
            r_spi_send_byte <= 8'hFF;
            r_sd_cmd_long_resp <= 0;
            r_sd_cmd_expected_short_resp <= 0;
            r_sd_cmd_expected_long_resp <= 0;
            r_sd_state_success <= 0;
            r_sd_state_fail <= 0;
            r_R1_found <= 0;
            r_FE_found <= 0;

            // SPI
            r_spi_slow <= 1;
            r_bytes_sent <= 0;
            r_send_complete <= 0;
            r_crc_pass <= 0;

            // CRC
            r_crc_reset <= 1;

            // FIFO
            r_fifo_in_ready <= 0;
        end
        
    end else begin
        // SPI
        r_spi_state <= sm_spi_state_next;
        r_send_complete <= sm_send_complete_next;
        
        // SD Card state machine
        case (r_sd_state)
            START_WAIT: begin
                // Wait 1ms
                // This assumes the clock is running at 100MHz. 
                // Will be longer at slower clock speeds, but 1ms is the minimum

                if (r_startup_counter == 100000) begin
                    // 1ms is up
                    r_sd_state <= STARTUP;
                end else begin
                    r_startup_counter = r_startup_counter + 1;
                end
            end

            STARTUP: begin
                // Wait 80 clock cycles
                // SD card needs 74 clock cycles, but 80 is easier
                r_spi_send_byte <= 8'hFF;

                if (r_bytes_sent == 0) begin
                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 10) begin
                            r_sd_state <= INIT_S_CMD0;
                            r_sd_cs <= 1;
                            r_bytes_sent <= 0;
                        end else begin
                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            INIT_S_CMD0: begin
                // Send CMD0 GO_IDLE_STATE
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= CMD0[63:56];
                    r_sd_command <= CMD0 << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BYTE;
                            r_bytes_sent <= 0;
                            
                            r_sd_cmd_expected_short_resp <= R1_IDLE;
                            r_sd_state_success <= INIT_S_CMD8;
                            r_sd_state_fail <= INIT_S_CMD0;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            INIT_S_CMD8: begin
                // Send CMD8 SEND_IF_COND
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= CMD8[63:56];
                    r_sd_command <= CMD8 << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BYTES;
                            r_bytes_sent <= 0;

                            r_sd_cmd_expected_long_resp <= 40'h01000001AA;
                            r_sd_state_success <= INIT_S_CMD58_1;
                            r_sd_state_fail <= INIT_S_CMD8;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            INIT_S_CMD58_1: begin
                // Send CMD58 READ_OCR
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= CMD58[63:56];
                    r_sd_command <= CMD58 << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BYTES;
                            r_bytes_sent <= 0;
                            
                            r_sd_cmd_expected_long_resp <= 40'h0100FF8000;
                            r_sd_state_success <= INIT_S_CMD55;
                            r_sd_state_fail <= INIT_S_CMD58_1;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            INIT_S_CMD55: begin
                // Send CMD55 APP_CMD
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= CMD55[63:56];
                    r_sd_command <= CMD55 << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BYTE;
                            r_bytes_sent <= 0;

                            r_sd_cmd_expected_short_resp <= R1_IDLE;
                            r_sd_state_success <= INIT_S_ACMD41;
                            r_sd_state_fail <= INIT_S_CMD55;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            INIT_S_ACMD41: begin
                // Send ACMD41 SD_SEND_OP_COND
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= ACMD41[63:56];
                    r_sd_command <= ACMD41 << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BYTE;
                            r_bytes_sent <= 0;

                            r_sd_cmd_expected_short_resp <= R1_ZERO;
                            r_sd_state_success <= INIT_S_CMD58_2;
                            r_sd_state_fail <= INIT_S_CMD55;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            INIT_S_CMD58_2: begin
                // Send CMD58 READ_OCR
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= CMD58[63:56];
                    r_sd_command <= CMD58 << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BYTES;
                            r_bytes_sent <= 0;
                            
                            r_sd_cmd_expected_long_resp <= 40'h00C0FF8000;
                            r_sd_state_success <= WAIT_FOR_INIT;
                            r_sd_state_fail <= INIT_S_CMD58_2;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            WAIT_FOR_INIT: begin
                // SD Card setup is done, able to switch to high speed
                r_spi_slow <= 0;
                r_setup_complete <= 1;
                r_sd_state <= IDLE;
            end

            IDLE: begin
                // Wait for a request
                if (iw_read) begin
                    r_sd_state <= READ_BLOCK_S;
                    r_sd_command <= {CMD17_1, iw_block, CMD17_2};
                    r_block_done <= 0;
                    r_crc_pass <= 0;
                end
            end

            READ_BYTE: begin
                r_spi_send_byte <= 8'hFF;

                if (r_bytes_sent == 0) begin
                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                end else begin
                    if (r_send_complete) begin
                        if (w_spi_rx_data == r_sd_cmd_expected_short_resp) begin
                            r_sd_state <= r_sd_state_success;
                            r_bytes_sent <= 0;
                            r_sd_cs <= 1;
                        end else if (r_bytes_sent > 7) begin
                            r_sd_state <= r_sd_state_fail;
                            r_sd_cs <= 1;
                            r_bytes_sent <= 0;
                        end else begin
                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            READ_BYTES: begin
                r_spi_send_byte <= 8'hFF;

                if (r_bytes_sent == 0) begin
                    r_sd_cmd_long_resp <= 0;
                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                end else begin
                    if (r_send_complete) begin
                        r_sd_cmd_long_resp <= (r_sd_cmd_long_resp << 8) + w_spi_rx_data;
                        if (r_bytes_sent > 7) begin
                            r_sd_state <= r_sd_state_fail;
                            r_sd_cs <= 1;
                            r_bytes_sent <= 0;
                        end else begin
                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                        
                        if (r_sd_cmd_long_resp == r_sd_cmd_expected_long_resp) begin
                            r_sd_state <= r_sd_state_success;
                            r_bytes_sent <= 0;
                            r_sd_cs <= 1;
                        end
                        
                    end
                end
            end

            READ_BLOCK_S: begin
                // Send command to read block
                if (r_bytes_sent == 0) begin
                    r_spi_send_byte <= r_sd_command[63:56];
                    r_sd_command <= r_sd_command << 8;

                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                    r_sd_cs <= 0;
                    r_crc_pass <= 0;
                    r_R1_found <= 0;
                    r_FE_found <= 0;
                    r_crc_reset <= 1;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent == 8) begin
                            r_sd_state <= READ_BLOCK_R;
                            r_bytes_sent <= 0;
                            
                            //r_sd_cmd_expected_short_resp <= R1_ZERO;
                            //r_sd_state_success <= READ_BLOCK_R;
                            //r_sd_state_fail <= READ_BLOCK_S;
                        end else begin
                            r_spi_send_byte <= r_sd_command[63:56];
                            r_sd_command <= r_sd_command << 8;

                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            READ_BLOCK_R: begin
                // Read block data
                r_spi_send_byte <= 8'hFF;

                if (r_bytes_sent == 0) begin
                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                end else begin
                    if (r_send_complete) begin
                        if (w_spi_rx_data == 8'h00 & ~r_R1_found) begin
                            r_R1_found <= 1;
                            r_start_send <= 1;
                            r_bytes_sent <= 1;
                        end else if (w_spi_rx_data == 8'hFE & ~r_FE_found) begin
                            r_FE_found <= 1;
                            r_start_send <= 1;
                            r_bytes_sent <= 1;
                            r_crc_reset <= 0;
                        end else if (r_bytes_sent > 511 & (r_R1_found & r_FE_found)) begin
                            r_sd_state <= READ_BLOCK_CRC;
                            r_bytes_sent <= 0;
                            r_block_done <= 1;
                            r_fifo_in_ready <= 1;
                        end else if (r_R1_found & r_FE_found) begin
                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                            r_fifo_in_ready <= 1;
                        end else begin
                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                        r_fifo_in_ready <= 0;
                        
                    end
                end
            end

            READ_BLOCK_CRC: begin
                // Read in the CRC value
                r_spi_send_byte <= 8'hFF;
                r_fifo_in_ready <= 0;

                if (r_bytes_sent == 0) begin
                    r_start_send <= 1;
                    r_bytes_sent <= 1;
                end else begin
                    if (r_send_complete) begin
                        if (r_bytes_sent > 1) begin
                            r_sd_state <= IDLE;
                            r_sd_cs <= 1;
                            r_bytes_sent <= 0;
                            if (w_crc_value == 0) begin
                                r_crc_pass <= 1;
                            end
                        end else begin
                            r_start_send <= 1;
                            r_bytes_sent <= r_bytes_sent + 1;
                        end
                    end else begin
                        r_start_send <= 0;
                    end
                end
            end

            default:  begin
                
            end
        endcase
    end
end

always @(*) begin: State_Machines
    // SPI State machine
    case (r_spi_state)
        SPI_IDLE: begin
            sm_spi_state_next = SPI_IDLE;
            if (r_start_send) begin
                sm_spi_state_next = SPI_INIT;
                sm_spi_recv_byte_next = 0;
            end else begin
                if (w_spi_rx_valid) begin
                    sm_spi_recv_byte_next = w_spi_rx_data;
                end else begin
                    sm_spi_recv_byte_next = 0;
                end
            end
            
            r_spi_tx_data = 0;
            r_spi_tx_valid = 0;
            sm_send_complete_next = 0;
        end

        SPI_INIT: begin
            // Set up the registers to send via SPI
            sm_spi_state_next = SPI_INIT;
            if (~w_spi_rx_valid) begin
                sm_spi_state_next = SPI_SEND;
            end

            r_spi_tx_data = r_spi_send_byte;
            r_spi_tx_valid = 1;

            sm_spi_recv_byte_next = 0;
            sm_send_complete_next = 0;
        end

        SPI_SEND: begin
            // Send the data and read back the result
            r_spi_tx_data = 0;
            r_spi_tx_valid = 0;
            sm_send_complete_next = 0;
            sm_spi_recv_byte_next = 0;
            sm_spi_state_next = SPI_SEND;

            if (w_spi_rx_valid) begin
                sm_spi_state_next = SPI_IDLE;
                sm_spi_recv_byte_next = w_spi_rx_data;
                sm_send_complete_next = 1;
            end
        end
        
        default: begin
            sm_spi_state_next = SPI_IDLE;
            sm_spi_recv_byte_next = 0;
            r_spi_tx_data = 0;
            r_spi_tx_valid = 0;
            sm_send_complete_next = 0;
        end
    endcase
    
end

/*
ila_0 dataprobe(
    .clk(iw_clk),
    .probe0(r_sd_state),
    .probe1(r_spi_tx_data),
    .probe2(w_spi_rx_data),
    .probe3(r_start_send),
    .probe4(ow_sclk),
    .probe5(ow_mosi),
    .probe6(iw_miso),
    .probe7(r_sd_cs),
    .probe8(w_crc_check_poly)
);
*/
endmodule
