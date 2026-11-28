// -----------------------------------------------------------------------------
// Module: ecc_regfile
// Description: Register file holding Jacobian point (X1, Y1, Z1) and base
//              point (Px, Py) for the ECC accelerator.
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module ecc_regfile (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         load_base,
    input  wire         set_inf,
    input  wire         set_base_pt,
    input  wire         wr_xyz,
    input  wire [255:0] in_px,
    input  wire [255:0] in_py,
    input  wire [255:0] in_x,
    input  wire [255:0] in_y,
    input  wire [255:0] in_z,
    output reg  [255:0] px,
    output reg  [255:0] py,
    output reg  [255:0] x1,
    output reg  [255:0] y1,
    output reg  [255:0] z1
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            px <= 256'd0;
            py <= 256'd0;
            x1 <= 256'd1;
            y1 <= 256'd1;
            z1 <= 256'd0;
        end else begin
            if (load_base) begin
                px <= in_px;
                py <= in_py;
            end
            if (set_inf) begin
                x1 <= 256'd1;
                y1 <= 256'd1;
                z1 <= 256'd0;
            end else if (set_base_pt) begin
                x1 <= in_px;
                y1 <= in_py;
                z1 <= 256'd1;
            end else if (wr_xyz) begin
                x1 <= in_x;
                y1 <= in_y;
                z1 <= in_z;
            end
        end
    end

endmodule
