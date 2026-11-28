// -----------------------------------------------------------------------------
// Module: ecc_malu
// Description: 256-bit Modular Arithmetic Logic Unit (MALU) for NIST P-256
//              Performs finite-field modular addition (op=0) and
//              modular subtraction (op=1) modulo P.
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module ecc_malu (
    input  wire         op,     // 0: (a + b) mod P, 1: (a - b) mod P
    input  wire [255:0] a,
    input  wire [255:0] b,
    output reg  [255:0] result
);

    localparam [255:0] P = 256'hFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF;

    wire [256:0] add_sum;
    wire [256:0] add_sub_p;
    wire [256:0] sub_diff;
    wire [256:0] sub_add_p;

    assign add_sum   = {1'b0, a} + {1'b0, b};
    assign add_sub_p = add_sum - {1'b0, P};

    assign sub_diff  = {1'b0, a} - {1'b0, b};
    assign sub_add_p = {1'b0, a} + {1'b0, P} - {1'b0, b};

    always @(*) begin
        if (op == 1'b0) begin
            // Modular Addition: if a + b >= P, return a + b - P
            if (add_sum >= {1'b0, P})
                result = add_sub_p[255:0];
            else
                result = add_sum[255:0];
        end else begin
            // Modular Subtraction: if a < b, return a + P - b
            if (a < b)
                result = sub_add_p[255:0];
            else
                result = sub_diff[255:0];
        end
    end

endmodule
