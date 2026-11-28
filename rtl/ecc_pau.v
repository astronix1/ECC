// -----------------------------------------------------------------------------
// Module: ecc_pau
// Description: Point Arithmetic Unit (PAU) for NIST P-256 (a = -3)
//              Supports:
//                op = 2'b00 : Jacobian Point Doubling (X1,Y1,Z1) -> (x3,y3,z3)
//                op = 2'b01 : Mixed Point Addition (X1,Y1,Z1)+(px,py,1) -> (x3,y3,z3)
//                op = 2'b10 : Jacobian to Affine (X1,Y1) using z_inv on px
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module ecc_pau (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [1:0]   op,
    input  wire [255:0] x1,
    input  wire [255:0] y1,
    input  wire [255:0] z1,
    input  wire [255:0] px,
    input  wire [255:0] py,
    output reg  [255:0] x3,
    output reg  [255:0] y3,
    output reg  [255:0] z3,
    output reg          done
);

    // FSM States
    localparam [5:0]
        ST_IDLE        = 6'd0,
        // Point Double
        ST_DBL_Z2      = 6'd1,
        ST_DBL_SUB     = 6'd2,
        ST_DBL_ADD     = 6'd3,
        ST_DBL_M1      = 6'd4,
        ST_DBL_M2      = 6'd5,
        ST_DBL_M3      = 6'd6,
        ST_DBL_Y2      = 6'd7,
        ST_DBL_S1      = 6'd8,
        ST_DBL_S2      = 6'd9,
        ST_DBL_S3      = 6'd10,
        ST_DBL_Y4      = 6'd11,
        ST_DBL_8Y4_1   = 6'd12,
        ST_DBL_8Y4_2   = 6'd13,
        ST_DBL_8Y4_3   = 6'd14,
        ST_DBL_M2_SQ   = 6'd15,
        ST_DBL_2S      = 6'd16,
        ST_DBL_X3      = 6'd17,
        ST_DBL_S_X3    = 6'd18,
        ST_DBL_M_SX3   = 6'd19,
        ST_DBL_Y3      = 6'd20,
        ST_DBL_Z3_1    = 6'd21,
        ST_DBL_Z3_2    = 6'd22,
        // Mixed Point Add
        ST_ADD_Z2      = 6'd23,
        ST_ADD_U2      = 6'd24,
        ST_ADD_Z3_T    = 6'd25,
        ST_ADD_S2      = 6'd26,
        ST_ADD_H       = 6'd27,
        ST_ADD_R       = 6'd28,
        ST_ADD_CHK     = 6'd29,
        ST_ADD_H2      = 6'd30,
        ST_ADD_H3      = 6'd31,
        ST_ADD_U1H2    = 6'd32,
        ST_ADD_R2      = 6'd33,
        ST_ADD_2U1H2   = 6'd34,
        ST_ADD_X3_1    = 6'd35,
        ST_ADD_X3_2    = 6'd36,
        ST_ADD_U1H2_X3 = 6'd37,
        ST_ADD_R_TERM  = 6'd38,
        ST_ADD_Y1H3    = 6'd39,
        ST_ADD_Y3      = 6'd40,
        ST_ADD_Z3      = 6'd41,
        // Jacobian to Affine
        ST_AFF_Z2      = 6'd42,
        ST_AFF_Z3      = 6'd43,
        ST_AFF_X       = 6'd44,
        ST_AFF_Y       = 6'd45,
        ST_DONE        = 6'd46;

    reg [5:0]   state;
    reg [255:0] t1, t2, t3, t4, t5;

    // MALU interface
    reg         alu_op;
    reg [255:0] alu_a, alu_b;
    wire [255:0] alu_res;

    ecc_malu u_malu (
        .op     (alu_op),
        .a      (alu_a),
        .b      (alu_b),
        .result (alu_res)
    );

    // Modular Multiplier interface
    reg          mult_start;
    reg  [255:0] mult_a, mult_b;
    wire [255:0] mult_res;
    wire         mult_done;
    reg          mult_launched;

    ecc_mod_mult u_mod_mult (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (mult_start),
        .a      (mult_a),
        .b      (mult_b),
        .result (mult_res),
        .done   (mult_done)
    );

    // Combinational mux for MALU inputs
    always @(*) begin
        alu_op = 1'b0;
        alu_a  = 256'd0;
        alu_b  = 256'd0;
        case (state)
            ST_DBL_SUB:     begin alu_op = 1'b1; alu_a = x1;  alu_b = t1;  end
            ST_DBL_ADD:     begin alu_op = 1'b0; alu_a = x1;  alu_b = t1;  end
            ST_DBL_M2:      begin alu_op = 1'b0; alu_a = t1;  alu_b = t1;  end
            ST_DBL_M3:      begin alu_op = 1'b0; alu_a = t2;  alu_b = t1;  end
            ST_DBL_S2:      begin alu_op = 1'b0; alu_a = t3;  alu_b = t3;  end
            ST_DBL_S3:      begin alu_op = 1'b0; alu_a = t3;  alu_b = t3;  end
            ST_DBL_8Y4_1:   begin alu_op = 1'b0; alu_a = t2;  alu_b = t2;  end
            ST_DBL_8Y4_2:   begin alu_op = 1'b0; alu_a = t2;  alu_b = t2;  end
            ST_DBL_8Y4_3:   begin alu_op = 1'b0; alu_a = t2;  alu_b = t2;  end
            ST_DBL_2S:      begin alu_op = 1'b0; alu_a = t3;  alu_b = t3;  end
            ST_DBL_X3:      begin alu_op = 1'b1; alu_a = t4;  alu_b = t5;  end
            ST_DBL_S_X3:    begin alu_op = 1'b1; alu_a = t3;  alu_b = x3;  end
            ST_DBL_Y3:      begin alu_op = 1'b1; alu_a = t4;  alu_b = t2;  end
            ST_DBL_Z3_2:    begin alu_op = 1'b0; alu_a = t4;  alu_b = t4;  end
            ST_ADD_H:       begin alu_op = 1'b1; alu_a = t2;  alu_b = x1;  end
            ST_ADD_R:       begin alu_op = 1'b1; alu_a = t3;  alu_b = y1;  end
            ST_ADD_2U1H2:   begin alu_op = 1'b0; alu_a = t5;  alu_b = t5;  end
            ST_ADD_X3_1:    begin alu_op = 1'b1; alu_a = t2;  alu_b = x3;  end
            ST_ADD_X3_2:    begin alu_op = 1'b1; alu_a = x3;  alu_b = t3;  end
            ST_ADD_U1H2_X3: begin alu_op = 1'b1; alu_a = t5;  alu_b = x3;  end
            ST_ADD_Y3:      begin alu_op = 1'b1; alu_a = t2;  alu_b = t4;  end
            default:        begin alu_op = 1'b0; alu_a = 256'd0; alu_b = 256'd0; end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= ST_IDLE;
            x3            <= 256'd0;
            y3            <= 256'd0;
            z3            <= 256'd0;
            done          <= 1'b0;
            t1            <= 256'd0;
            t2            <= 256'd0;
            t3            <= 256'd0;
            t4            <= 256'd0;
            t5            <= 256'd0;
            mult_start    <= 1'b0;
            mult_a        <= 256'd0;
            mult_b        <= 256'd0;
            mult_launched <= 1'b0;
        end else begin
            done       <= 1'b0;
            mult_start <= 1'b0;

            case (state)
                ST_IDLE: begin
                    mult_launched <= 1'b0;
                    if (start) begin
                        if (op == 2'b00) begin
                            if (y1 == 256'd0 || z1 == 256'd0) begin
                                x3    <= 256'd1;
                                y3    <= 256'd1;
                                z3    <= 256'd0;
                                state <= ST_DONE;
                            end else begin
                                state <= ST_DBL_Z2;
                            end
                        end else if (op == 2'b01) begin
                            if (z1 == 256'd0) begin
                                x3    <= px;
                                y3    <= py;
                                z3    <= 256'd1;
                                state <= ST_DONE;
                            end else begin
                                state <= ST_ADD_Z2;
                            end
                        end else begin
                            state <= ST_AFF_Z2;
                        end
                    end
                end

                // ---- Point Doubling ----
                ST_DBL_Z2: begin
                    if (!mult_launched) begin
                        mult_a <= z1; mult_b <= z1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t1 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_SUB;
                    end
                end
                ST_DBL_SUB:   begin t2 <= alu_res; state <= ST_DBL_ADD; end
                ST_DBL_ADD:   begin t3 <= alu_res; state <= ST_DBL_M1;  end
                ST_DBL_M1: begin
                    if (!mult_launched) begin
                        mult_a <= t2; mult_b <= t3; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t1 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_M2;
                    end
                end
                ST_DBL_M2:    begin t2 <= alu_res; state <= ST_DBL_M3; end
                ST_DBL_M3:    begin t1 <= alu_res; state <= ST_DBL_Y2; end
                ST_DBL_Y2: begin
                    if (!mult_launched) begin
                        mult_a <= y1; mult_b <= y1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_S1;
                    end
                end
                ST_DBL_S1: begin
                    if (!mult_launched) begin
                        mult_a <= x1; mult_b <= t2; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t3 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_S2;
                    end
                end
                ST_DBL_S2:    begin t3 <= alu_res; state <= ST_DBL_S3; end
                ST_DBL_S3:    begin t3 <= alu_res; state <= ST_DBL_Y4; end
                ST_DBL_Y4: begin
                    if (!mult_launched) begin
                        mult_a <= t2; mult_b <= t2; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_8Y4_1;
                    end
                end
                ST_DBL_8Y4_1: begin t2 <= alu_res; state <= ST_DBL_8Y4_2; end
                ST_DBL_8Y4_2: begin t2 <= alu_res; state <= ST_DBL_8Y4_3; end
                ST_DBL_8Y4_3: begin t2 <= alu_res; state <= ST_DBL_M2_SQ; end
                ST_DBL_M2_SQ: begin
                    if (!mult_launched) begin
                        mult_a <= t1; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t4 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_2S;
                    end
                end
                ST_DBL_2S:    begin t5 <= alu_res; state <= ST_DBL_X3;    end
                ST_DBL_X3:    begin x3 <= alu_res; state <= ST_DBL_S_X3;  end
                ST_DBL_S_X3:  begin t4 <= alu_res; state <= ST_DBL_M_SX3; end
                ST_DBL_M_SX3: begin
                    if (!mult_launched) begin
                        mult_a <= t1; mult_b <= t4; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t4 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_Y3;
                    end
                end
                ST_DBL_Y3:    begin y3 <= alu_res; state <= ST_DBL_Z3_1; end
                ST_DBL_Z3_1: begin
                    if (!mult_launched) begin
                        mult_a <= y1; mult_b <= z1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t4 <= mult_res; mult_launched <= 1'b0; state <= ST_DBL_Z3_2;
                    end
                end
                ST_DBL_Z3_2:  begin z3 <= alu_res; state <= ST_DONE; end

                // ---- Mixed Point Addition ----
                ST_ADD_Z2: begin
                    if (!mult_launched) begin
                        mult_a <= z1; mult_b <= z1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t1 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_U2;
                    end
                end
                ST_ADD_U2: begin
                    if (!mult_launched) begin
                        mult_a <= px; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_Z3_T;
                    end
                end
                ST_ADD_Z3_T: begin
                    if (!mult_launched) begin
                        mult_a <= z1; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t1 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_S2;
                    end
                end
                ST_ADD_S2: begin
                    if (!mult_launched) begin
                        mult_a <= py; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t3 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_H;
                    end
                end
                ST_ADD_H: begin t1 <= alu_res; state <= ST_ADD_R; end
                ST_ADD_R: begin t4 <= alu_res; state <= ST_ADD_CHK; end
                ST_ADD_CHK: begin
                    if (t1 == 256'd0) begin
                        if (t4 == 256'd0) begin
                            state <= ST_DBL_Z2;
                        end else begin
                            x3    <= 256'd1;
                            y3    <= 256'd1;
                            z3    <= 256'd0;
                            state <= ST_DONE;
                        end
                    end else begin
                        state <= ST_ADD_H2;
                    end
                end
                ST_ADD_H2: begin
                    if (!mult_launched) begin
                        mult_a <= t1; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_H3;
                    end
                end
                ST_ADD_H3: begin
                    if (!mult_launched) begin
                        mult_a <= t1; mult_b <= t2; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t3 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_U1H2;
                    end
                end
                ST_ADD_U1H2: begin
                    if (!mult_launched) begin
                        mult_a <= x1; mult_b <= t2; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t5 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_R2;
                    end
                end
                ST_ADD_R2: begin
                    if (!mult_launched) begin
                        mult_a <= t4; mult_b <= t4; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_2U1H2;
                    end
                end
                ST_ADD_2U1H2:   begin x3 <= alu_res; state <= ST_ADD_X3_1;    end
                ST_ADD_X3_1:    begin x3 <= alu_res; state <= ST_ADD_X3_2;    end
                ST_ADD_X3_2:    begin x3 <= alu_res; state <= ST_ADD_U1H2_X3; end
                ST_ADD_U1H2_X3: begin t5 <= alu_res; state <= ST_ADD_R_TERM;  end
                ST_ADD_R_TERM: begin
                    if (!mult_launched) begin
                        mult_a <= t4; mult_b <= t5; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_Y1H3;
                    end
                end
                ST_ADD_Y1H3: begin
                    if (!mult_launched) begin
                        mult_a <= y1; mult_b <= t3; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t4 <= mult_res; mult_launched <= 1'b0; state <= ST_ADD_Y3;
                    end
                end
                ST_ADD_Y3: begin y3 <= alu_res; state <= ST_ADD_Z3; end
                ST_ADD_Z3: begin
                    if (!mult_launched) begin
                        mult_a <= z1; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        z3 <= mult_res; mult_launched <= 1'b0; state <= ST_DONE;
                    end
                end

                // ---- Jacobian to Affine (px holds z_inv) ----
                ST_AFF_Z2: begin
                    if (!mult_launched) begin
                        mult_a <= px; mult_b <= px; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t1 <= mult_res; mult_launched <= 1'b0; state <= ST_AFF_Z3;
                    end
                end
                ST_AFF_Z3: begin
                    if (!mult_launched) begin
                        mult_a <= px; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        t2 <= mult_res; mult_launched <= 1'b0; state <= ST_AFF_X;
                    end
                end
                ST_AFF_X: begin
                    if (!mult_launched) begin
                        mult_a <= x1; mult_b <= t1; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        x3 <= mult_res; mult_launched <= 1'b0; state <= ST_AFF_Y;
                    end
                end
                ST_AFF_Y: begin
                    if (!mult_launched) begin
                        mult_a <= y1; mult_b <= t2; mult_start <= 1'b1; mult_launched <= 1'b1;
                    end else if (mult_done) begin
                        y3 <= mult_res; z3 <= 256'd1; mult_launched <= 1'b0; state <= ST_DONE;
                    end
                end

                ST_DONE: begin
                    done  <= 1'b1;
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule
