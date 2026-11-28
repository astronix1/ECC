// -----------------------------------------------------------------------------
// Module: ecc_mod_mult
// Description: 256-bit Sequential Radix-2 Interleaved Modular Multiplier
//              Computes result = (a * b) mod P in 256 clock cycles.
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module ecc_mod_mult (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [255:0] a,
    input  wire [255:0] b,
    output reg  [255:0] result,
    output reg          done
);

    localparam [257:0] P   = 258'h0FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF;
    localparam [257:0] P2  = 258'h1FFFFFFFE00000002000000000000000000000001FFFFFFFFFFFFFFFFFFFFFFFE; // 2*P

    reg         busy;
    reg [7:0]   bit_cnt;
    reg [255:0] reg_a;
    reg [255:0] reg_b;
    reg [257:0] acc;

    // Next accumulator value for one radix-2 step
    wire [257:0] acc_shifted = {acc[256:0], 1'b0};
    wire [257:0] acc_added   = reg_b[255] ? (acc_shifted + {2'b00, reg_a}) : acc_shifted;
    wire [257:0] acc_reduced = (acc_added >= P2) ? (acc_added - P2) :
                               (acc_added >= P)  ? (acc_added - P)  : acc_added;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy    <= 1'b0;
            bit_cnt <= 8'd0;
            reg_a   <= 256'd0;
            reg_b   <= 256'd0;
            acc     <= 258'd0;
            result  <= 256'd0;
            done    <= 1'b0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                busy    <= 1'b1;
                bit_cnt <= 8'd255;
                reg_a   <= a;
                reg_b   <= b;
                acc     <= 258'd0;
            end else if (busy) begin
                acc   <= acc_reduced;
                reg_b <= {reg_b[254:0], 1'b0};
                if (bit_cnt == 8'd0) begin
                    busy   <= 1'b0;
                    result <= acc_reduced[255:0];
                    done   <= 1'b1;
                end else begin
                    bit_cnt <= bit_cnt - 8'd1;
                end
            end
        end
    end

endmodule
