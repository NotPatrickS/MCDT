//------------------------------------------------------------------------------
// Original version: 9/10/2017 mcdt multi-channel data distributor arbiter
//------------------------------------------------------------------------------

module arbiter (
    input                    clk_i,
    input                    rstn_i,
    // Slave interface
    input  [31:0]            slv0_data_i,
    input  [31:0]            slv1_data_i,
    input  [31:0]            slv2_data_i,
    input                    slv0_req_i,
    input                    slv1_req_i,
    input                    slv2_req_i,
    input                    slv0_val_i,
    input                    slv1_val_i,
    input                    slv2_val_i,
    // Ack to slave FIFO
    output                   a2s0_ack_o,
    output                   a2s1_ack_o,
    output                   a2s2_ack_o,
    // MCDT output interface
    output reg               data_val_o,
    output reg [1:0]         arb_id_o,
    output reg [31:0]        arb_data_o
);

// ---------------------------
// Internal signals
// ---------------------------
reg [1:0] grant;  // 00: slv0, 01: slv1, 10: slv2, 11: idle
reg [1:0] next_grant;

// ---------------------------
// Priority arbitration logic (fixed priority: slv0 > slv1 > slv2)
// ---------------------------
always @(*) begin
    if (slv0_req_i && slv0_val_i) begin
        next_grant = 2'b00;
    end else if (slv1_req_i && slv1_val_i) begin
        next_grant = 2'b01;
    end else if (slv2_req_i && slv2_val_i) begin
        next_grant = 2'b10;
    end else begin
        next_grant = 2'b11;
    end
end

// ---------------------------
// Grant register
// ---------------------------
always @(posedge clk_i or negedge rstn_i) begin
    if (!rstn_i) begin
        grant <= 2'b11;
    end else begin
        grant <= next_grant;
    end
end

// ---------------------------
// Acknowledge generation (ack = grant & req & val)
// ---------------------------
assign a2s0_ack_o = (grant == 2'b00) && slv0_req_i && slv0_val_i;
assign a2s1_ack_o = (grant == 2'b01) && slv1_req_i && slv1_val_i;
assign a2s2_ack_o = (grant == 2'b10) && slv2_req_i && slv2_val_i;

// ---------------------------
// MCDT output generation
// ---------------------------
always @(posedge clk_i or negedge rstn_i) begin
    if (!rstn_i) begin
        data_val_o <= 1'b0;
        arb_id_o   <= 2'b11;
        arb_data_o <= 32'h0;
    end else begin
        case (grant)
            2'b00: begin
                data_val_o <= slv0_val_i;
                arb_id_o   <= 2'b00;
                arb_data_o <= slv0_data_i;
            end
            2'b01: begin
                data_val_o <= slv1_val_i;
                arb_id_o   <= 2'b01;
                arb_data_o <= slv1_data_i;
            end
            2'b10: begin
                data_val_o <= slv2_val_i;
                arb_id_o   <= 2'b10;
                arb_data_o <= slv2_data_i;
            end
            default: begin
                data_val_o <= 1'b0;
                arb_id_o   <= 2'b11;
                arb_data_o <= 32'h0;
            end
        endcase
    end
end

endmodule