`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/19/2024 10:09:05 PM
// Design Name: 
// Module Name: sd_w_ram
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


module sd_w_ram(
    input clk,
    input rst,
    output [7:0] LED,
    input [3:0] sw_in,
    output sd_clk,
    output sd_cs,
    input sd_miso,
    output sd_mosi,

    // DDR3 Physical Interface Signals
    //Inouts
    inout  [15:0] ddr3_dq,
    inout  [1:0]  ddr3_dqs_n,
    inout  [1:0]  ddr3_dqs_p,
    // Outputs
    output [13:0] ddr3_addr,
    output [2:0]  ddr3_ba,
    output ddr3_ras_n,
    output ddr3_cas_n,
    output ddr3_we_n,
    output ddr3_reset_n,
    output [0:0] ddr3_ck_p,
    output [0:0] ddr3_ck_n,
    output [0:0] ddr3_cke,
    output [0:0] ddr3_cs_n,
    output [1:0] ddr3_dm,
    output [0:0] ddr3_odt
    );

wire w_clk;
wire w_locked;
wire w_clock_wait;

wire w_reset;

wire w_sd_ready;
wire [7:0] w_sd_out_byte;
wire ow_block_ready;
wire ow_crc_pass;
reg read_block, block_read;
wire w_fifo_empty;
wire w_fifo_full;
wire w_read_byte;


reg [9:0] r_power_on_reset = 0;

always @(posedge clk) begin
    if (r_power_on_reset != 1023) begin
        r_power_on_reset <= r_power_on_reset + 1;
    end
end


assign w_reset = (r_power_on_reset == 1023) | rst;




wire w_clk200, w_clk40;

clk_wiz_1 clk_wiz(
    .reset(w_reset),
    .clk_in1(clk),
    .clk_200(w_clk200),
    .clk40(w_clk40),
    .locked(w_locked)
);

localparam ADDR = 32'h0000000000000800;

reg r_read_byte;
reg r_block_copied;
reg [9:0] r_byte_counter;
reg [8:0] r_ram_addr;
wire [7:0] w_ram_data;
wire [8:0] w_ram_addr;
reg [127:0] r_data_for_ram;

sd_card  sd_card_inst (
    .iw_clk(w_clk),
    .iw_fifo_clk(w_clk),
    .iw_rst(w_reset),
    .iw_block(ADDR),
    .iw_read(read_block),
    .iw_pull_byte(r_read_byte),
    .ow_ready(w_sd_ready),
    .ow_out_byte(w_sd_out_byte),
    .ow_block_ready(ow_block_ready),
    .ow_crc_pass(ow_crc_pass),
    .ow_fifo_empty(w_fifo_empty),
    .ow_fifo_full(w_fifo_full),
    .iw_miso(sd_miso),
    .ow_mosi(sd_mosi),
    .ow_sclk(sd_clk),
    .ow_cs(sd_cs)
);

localparam CMD_WRITE = 3'b000;
localparam CMD_READ = 3'b001;

wire w_ram_calib_done;

reg  [27:0] r_ram_app_addr = 0;
reg  [2:0]  r_ram_app_cmd = 0;
reg  r_ram_app_en;
wire w_ram_app_rdy;

reg  [127:0] r_ram_app_wdf_data;
wire w_ram_app_wdf_end = 1;
reg  r_ram_wdf_en;
wire w_ram_app_wdf_rdy;

reg [127:0] r_ram_rd_data;
reg [15:0] r_ram_app_wdf_mask = 0;
wire w_ram_app_rd_data_end;
wire r_ram_rd_valid;

wire w_ram_app_sr_req = 0;
wire w_ram_app_ref_req = 0;
wire w_ram_app_zq_req = 0;
wire w_ram_app_sr_active;
wire w_ram_app_ref_ack;
wire w_ram_app_zq_ack;

wire w_ram_ui_clk;
wire w_ram_ui_clk_sync_rst;

wire sys_clk_i;

sd_ram memory(
    // DDR3 Physical interface ports
    .ddr3_addr   (ddr3_addr),
    .ddr3_ba     (ddr3_ba),
    .ddr3_cas_n  (ddr3_cas_n),
    .ddr3_ck_n   (ddr3_ck_n),
    .ddr3_ck_p   (ddr3_ck_p),
    .ddr3_cke    (ddr3_cke),
    .ddr3_ras_n  (ddr3_ras_n),
    .ddr3_reset_n(ddr3_reset_n),
    .ddr3_we_n   (ddr3_we_n),
    .ddr3_dq     (ddr3_dq),
    .ddr3_dqs_n  (ddr3_dqs_n),
    .ddr3_dqs_p  (ddr3_dqs_p),
    .ddr3_cs_n   (ddr3_cs_n),
    .ddr3_dm     (ddr3_dm),
    .ddr3_odt    (ddr3_odt),

    .init_calib_complete (w_ram_calib_done),

    // User interface ports
    .app_addr    (r_ram_app_addr),
    .app_cmd     (r_ram_app_cmd),
    .app_en      (r_ram_app_en),
    .app_wdf_data(r_ram_app_wdf_data),
    .app_wdf_end (w_ram_app_wdf_end),
    .app_wdf_wren(r_ram_wdf_en),
    .app_rd_data (r_ram_rd_data),
    .app_rd_data_end (w_ram_app_rd_data_end),
    .app_rd_data_valid (w_ram_rd_valid),
    .app_rdy     (w_ram_app_rdy),
    .app_wdf_rdy (w_ram_app_wdf_rdy),
    .app_sr_req  (w_ram_app_sr_req),
    .app_ref_req (w_ram_app_ref_req),
    .app_zq_req  (w_ram_app_zq_req),
    .app_sr_active(w_ram_app_sr_active),
    .app_ref_ack (w_ram_app_ref_ack),
    .app_zq_ack  (w_ram_app_zq_ack),
    .ui_clk      (w_ram_ui_clk),
    .ui_clk_sync_rst (w_ram_ui_clk_sync_rst),
    .app_wdf_mask(r_ram_app_wdf_mask),
    // Clock and Reset input ports
    .sys_clk_i (w_clk200),
    .sys_rst (w_reset)
);

always @(posedge w_ram_ui_clk) begin
    if (w_ram_calib_done) begin
        
    end
end

reg [127:0] r_data_from_sd;
reg [3:0] r_ram_byte_count;

reg r_write_data, r_write_ack;
reg [3:0] r_ram_state;

always @(posedge w_clk) begin
    if (~w_locked | w_reset) begin
        read_block <= 0;
        block_read <= 0;

        r_block_copied <= 0;
        r_byte_counter <= -1;
        r_ram_byte_count <= 0;

        r_data_from_sd <= 0;
        r_ram_wdf_en <= 0;

        r_ram_addr <= 0;
    end else if (w_sd_ready) begin
        if (~block_read) begin
            block_read <= 1;
            read_block <= 1;
        end else begin
            read_block <= 0;
        end

        if (ow_block_ready & ~r_block_copied) begin
            r_read_byte <= 1;
            r_byte_counter <= r_byte_counter + 1;
            r_ram_byte_count <= r_ram_byte_count + 1;
            r_data_from_sd <= {r_data_from_sd[119:0], w_sd_out_byte};

            if(r_byte_counter == 511) begin
                r_block_copied <= 1;
                r_read_byte <= 0;
            end

            if (r_ram_byte_count == 15) begin
                r_write_data <= 1;
            end else begin
                if (r_write_ack) begin
                    r_write_data <= 0;
                end
                
            end

        end
    end
end

always @(posedge w_ram_ui_clk) begin
    if (~w_ram_calib_done | w_reset) begin
        r_ram_state <= 0;
    end else begin
        case (r_ram_state)
            0: begin
                if (r_write_data) begin
                    r_ram_state <= 1;
                    r_write_ack <= 1;
                end else begin
                    r_write_ack <= 0;
                end
            end 

            1: begin
                r_ram_rd_data <= r_data_from_sd;
                r_ram_wdf_en <= 1;
                r_ram_app_en <= 1;
                r_ram_app_cmd <= CMD_WRITE;

                r_ram_app_wdf_mask <= 16'h0000;

            end

            2: begin
                if (r_ram_app_en & w_ram_app_rdy) begin
                    r_ram_app_en <= 0;
                end

                if (r_ram_wdf_en & w_ram_app_wdf_rdy) begin
                    r_ram_wdf_en <= 0;
                end
            end

            3: begin
                
            end

            4: begin
                
            end

            default: begin
                
            end
        endcase
    end

    
end


endmodule


module handshake(
    input clk,
    input init_handshake,
    input in_signal,
    input out_sig_confirm,
    output out_signal,
    output in_sig_confrm 
);

reg r_out_sig, r_out_confirm;

always @(posedge clk ) begin
    if (init_handshake) begin
        r_out_sig <= 1;
    end else begin
        r_out_sig <= 0;
        r_out_confirm <= 0;
    end
end

endmodule