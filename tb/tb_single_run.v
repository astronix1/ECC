`timescale 1ns / 1ps

module tb_single_run;
    reg          clk, rst_n, start;
    reg  [255:0] scalar_k, px, py;
    wire [255:0] qx, qy;
    wire         busy, done;

    ecc_top dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .scalar_k (scalar_k),
        .px       (px),
        .py       (py),
        .qx       (qx),
        .qy       (qy),
        .busy     (busy),
        .done     (done)
    );

    always #5 clk = ~clk;

    integer cyc_cnt, cyc_start;
    reg [2:0] prev_state;

    always @(posedge clk) begin
        if (rst_n) begin
            cyc_cnt <= cyc_cnt + 1;
            if (dut.state !== prev_state) begin
                $display("TRACE %0d %0d %0d %0d %0d %0d",
                    cyc_cnt, dut.state, dut.bit_idx, dut.pau_op, dut.pau_done, dut.inv_done);
                prev_state <= dut.state;
            end
        end
    end

    initial begin
        clk = 0; rst_n = 0; start = 0;
        cyc_cnt = 0; prev_state = 3'd7;
        px = 256'h6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296;
        py = 256'h4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5;
        scalar_k = 256'd1;

        if (!$value$plusargs("K=%h", scalar_k)) begin
            scalar_k = 256'd1;
        end
        if ($value$plusargs("PX=%h", px)) begin end
        if ($value$plusargs("PY=%h", py)) begin end

        #20 rst_n = 1;
        @(negedge clk);
        cyc_start = cyc_cnt;
        start = 1;
        @(negedge clk);
        start = 0;

        wait(done == 1'b1);
        @(posedge clk);
        $display("RESULT qx=%064x qy=%064x cycles=%0d", qx, qy, cyc_cnt - cyc_start);
        $finish;
    end
endmodule
