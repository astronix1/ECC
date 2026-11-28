// -----------------------------------------------------------------------------
// Module: ecc_top
// Description: Top-Level NIST P-256 ECC Scalar Point Multiplication Core
//              Computes Q = k * P using MSB-first Double-and-Add in Jacobian
//              coordinates followed by Modular Inversion to Affine (qx, qy).
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module ecc_top (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [255:0] scalar_k,
    input  wire [255:0] px,
    input  wire [255:0] py,
    output reg  [255:0] qx,
    output reg  [255:0] qy,
    output reg          busy,
    output reg          done
);

    localparam [2:0]
        CTRL_IDLE    = 3'd0,
        CTRL_INIT    = 3'd7,
        CTRL_DBL     = 3'd1,
        CTRL_ADD     = 3'd2,
        CTRL_NEXT    = 3'd3,
        CTRL_INV     = 3'd4,
        CTRL_AFF     = 3'd5,
        CTRL_DONE    = 3'd6;

    reg [2:0]   state;
    reg [255:0] k_reg;
    reg [7:0]   bit_idx;

    // Register file signals
    reg          rf_load_base;
    reg          rf_set_inf;
    reg          rf_set_base_pt;
    reg          rf_wr_xyz;
    wire [255:0] rf_px, rf_py, rf_x1, rf_y1, rf_z1;

    // PAU signals
    reg          pau_start;
    reg  [1:0]   pau_op;
    reg  [255:0] pau_px_in;
    wire [255:0] pau_x3, pau_y3, pau_z3;
    wire         pau_done;
    reg          pau_launched;

    // Modular Inverter signals
    reg          inv_start;
    wire [255:0] inv_res;
    wire         inv_done;
    reg          inv_launched;
    reg  [255:0] z_inv_reg;

    ecc_regfile u_regfile (
        .clk         (clk),
        .rst_n       (rst_n),
        .load_base   (rf_load_base),
        .set_inf     (rf_set_inf),
        .set_base_pt (rf_set_base_pt),
        .wr_xyz      (rf_wr_xyz),
        .in_px       (px),
        .in_py       (py),
        .in_x        (pau_x3),
        .in_y        (pau_y3),
        .in_z        (pau_z3),
        .px          (rf_px),
        .py          (rf_py),
        .x1          (rf_x1),
        .y1          (rf_y1),
        .z1          (rf_z1)
    );

    ecc_pau u_pau (
        .clk   (clk),
        .rst_n (rst_n),
        .start (pau_start),
        .op    (pau_op),
        .x1    (rf_x1),
        .y1    (rf_y1),
        .z1    (rf_z1),
        .px    (pau_px_in),
        .py    (rf_py),
        .x3    (pau_x3),
        .y3    (pau_y3),
        .z3    (pau_z3),
        .done  (pau_done)
    );

    ecc_mod_inv u_mod_inv (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (inv_start),
        .a      (rf_z1),
        .result (inv_res),
        .done   (inv_done)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= CTRL_IDLE;
            k_reg          <= 256'd0;
            bit_idx        <= 8'd0;
            qx             <= 256'd0;
            qy             <= 256'd0;
            busy           <= 1'b0;
            done           <= 1'b0;
            rf_load_base   <= 1'b0;
            rf_set_inf     <= 1'b0;
            rf_set_base_pt <= 1'b0;
            rf_wr_xyz      <= 1'b0;
            pau_start      <= 1'b0;
            pau_op         <= 2'b00;
            pau_px_in      <= 256'd0;
            pau_launched   <= 1'b0;
            inv_start      <= 1'b0;
            inv_launched   <= 1'b0;
            z_inv_reg      <= 256'd0;
        end else begin
            done           <= 1'b0;
            rf_load_base   <= 1'b0;
            rf_set_inf     <= 1'b0;
            rf_set_base_pt <= 1'b0;
            rf_wr_xyz      <= 1'b0;
            pau_start      <= 1'b0;
            inv_start      <= 1'b0;

            case (state)
                CTRL_IDLE: begin
                    pau_launched <= 1'b0;
                    inv_launched <= 1'b0;
                    if (start) begin
                        k_reg        <= scalar_k;
                        bit_idx      <= 8'd255;
                        rf_load_base <= 1'b1;
                        rf_set_inf   <= 1'b1;
                        busy         <= 1'b1;
                        state        <= CTRL_INIT;
                    end else begin
                        busy <= 1'b0;
                    end
                end

                CTRL_INIT: begin
                    state <= CTRL_DBL;
                end

                CTRL_DBL: begin
                    // Skip doubling if current point is at infinity (z1 == 0)
                    if (rf_z1 == 256'd0) begin
                        if (k_reg[255]) begin
                            rf_set_base_pt <= 1'b1;
                        end
                        state <= CTRL_NEXT;
                    end else begin
                        if (!pau_launched) begin
                            pau_op       <= 2'b00; // Point Double
                            pau_px_in    <= rf_px;
                            pau_start    <= 1'b1;
                            pau_launched <= 1'b1;
                        end else if (pau_done) begin
                            rf_wr_xyz    <= 1'b1;
                            pau_launched <= 1'b0;
                            if (k_reg[255])
                                state <= CTRL_ADD;
                            else
                                state <= CTRL_NEXT;
                        end
                    end
                end

                CTRL_ADD: begin
                    if (!pau_launched) begin
                        pau_op       <= 2'b01; // Mixed Point Add
                        pau_px_in    <= rf_px;
                        pau_start    <= 1'b1;
                        pau_launched <= 1'b1;
                    end else if (pau_done) begin
                        rf_wr_xyz    <= 1'b1;
                        pau_launched <= 1'b0;
                        state        <= CTRL_NEXT;
                    end
                end

                CTRL_NEXT: begin
                    k_reg <= {k_reg[254:0], 1'b0};
                    if (bit_idx == 8'd0) begin
                        state <= CTRL_INV;
                    end else begin
                        bit_idx <= bit_idx - 8'd1;
                        state   <= CTRL_DBL;
                    end
                end

                CTRL_INV: begin
                    if (rf_z1 == 256'd0) begin
                        qx    <= 256'd0;
                        qy    <= 256'd0;
                        state <= CTRL_DONE;
                    end else if (!inv_launched) begin
                        inv_start    <= 1'b1;
                        inv_launched <= 1'b1;
                    end else if (inv_done) begin
                        z_inv_reg    <= inv_res;
                        inv_launched <= 1'b0;
                        state        <= CTRL_AFF;
                    end
                end

                CTRL_AFF: begin
                    if (!pau_launched) begin
                        pau_op       <= 2'b10; // Jacobian to Affine
                        pau_px_in    <= z_inv_reg;
                        pau_start    <= 1'b1;
                        pau_launched <= 1'b1;
                    end else if (pau_done) begin
                        qx           <= pau_x3;
                        qy           <= pau_y3;
                        pau_launched <= 1'b0;
                        state        <= CTRL_DONE;
                    end
                end

                CTRL_DONE: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= CTRL_IDLE;
                end

                default: state <= CTRL_IDLE;
            endcase
        end
    end

endmodule
