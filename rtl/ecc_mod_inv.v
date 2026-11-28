// -----------------------------------------------------------------------------
// Module: ecc_mod_inv
// Description: 256-bit Sequential Modular Inverter using Binary Extended GCD
//              Computes result = a^(-1) mod P for 0 < a < P.
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module ecc_mod_inv (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [255:0] a,
    output reg  [255:0] result,
    output reg          done
);

    localparam [255:0] P = 256'hFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF;

    reg         busy;
    reg [255:0] u, v;
    reg [255:0] x1, x2;

    wire [256:0] x1_plus_p = {1'b0, x1} + {1'b0, P};
    wire [256:0] x2_plus_p = {1'b0, x2} + {1'b0, P};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy   <= 1'b0;
            u      <= 256'd0;
            v      <= 256'd0;
            x1     <= 256'd0;
            x2     <= 256'd0;
            result <= 256'd0;
            done   <= 1'b0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                if (a == 256'd0) begin
                    result <= 256'd0;
                    done   <= 1'b1;
                end else begin
                    busy <= 1'b1;
                    u    <= a;
                    v    <= P;
                    x1   <= 256'd1;
                    x2   <= 256'd0;
                end
            end else if (busy) begin
                if (u == 256'd1) begin
                    busy   <= 1'b0;
                    result <= x1;
                    done   <= 1'b1;
                end else if (v == 256'd1) begin
                    busy   <= 1'b0;
                    result <= x2;
                    done   <= 1'b1;
                end else if (u[0] == 1'b0) begin
                    u  <= {1'b0, u[255:1]};
                    x1 <= (x1[0] == 1'b0) ? {1'b0, x1[255:1]} : x1_plus_p[256:1];
                end else if (v[0] == 1'b0) begin
                    v  <= {1'b0, v[255:1]};
                    x2 <= (x2[0] == 1'b0) ? {1'b0, x2[255:1]} : x2_plus_p[256:1];
                end else if (u >= v) begin
                    u  <= u - v;
                    x1 <= (x1 >= x2) ? (x1 - x2) : (x1_plus_p[255:0] - x2);
                end else begin
                    v  <= v - u;
                    x2 <= (x2 >= x1) ? (x2 - x1) : (x2_plus_p[255:0] - x1);
                end
            end
        end
    end

endmodule
