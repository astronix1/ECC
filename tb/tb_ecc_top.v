`timescale 1ns / 1ps

module tb_ecc_top;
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

    integer fd, rc, pass_cnt, fail_cnt, vec_idx;
    integer cyc_start, cyc_cnt;
    reg [255:0] exp_qx, exp_qy;

    always @(posedge clk) begin
        if (rst_n) cyc_cnt <= cyc_cnt + 1;
    end

    initial begin
        $dumpfile("sim/ecc_top.vcd");
        $dumpvars(1, tb_ecc_top);
        $dumpvars(1, dut);

        clk = 0; rst_n = 0; start = 0;
        scalar_k = 0; px = 0; py = 0;
        pass_cnt = 0; fail_cnt = 0; vec_idx = 0; cyc_cnt = 0;
        #20 rst_n = 1;

        fd = $fopen("sim/vectors/ecc_core_vectors.hex", "r");
        if (fd == 0) begin
            $display("ERROR: Cannot open sim/vectors/ecc_core_vectors.hex");
            $finish;
        end

        while (!$feof(fd)) begin
            rc = $fscanf(fd, "%h %h %h %h %h\n", scalar_k, px, py, exp_qx, exp_qy);
            if (rc == 5) begin
                vec_idx = vec_idx + 1;
                if (vec_idx > 2) $dumpoff;
                @(negedge clk);
                cyc_start = cyc_cnt;
                start = 1;
                @(negedge clk);
                start = 0;
                wait(done == 1'b1);
                @(posedge clk);
                if (qx === exp_qx && qy === exp_qy) begin
                    $display("[PASS] Vector %0d (%0d cycles): Qx=%h", vec_idx, cyc_cnt - cyc_start, qx);
                    $fflush();
                    pass_cnt = pass_cnt + 1;
                end else begin
                    $display("[FAIL] Vector %0d:", vec_idx);
                    $display("       Got Qx=%h Qy=%h", qx, qy);
                    $display("       Exp Qx=%h Qy=%h", exp_qx, exp_qy);
                    $fflush();
                    fail_cnt = fail_cnt + 1;
                end
            end
        end

        $fclose(fd);
        $display("[tb_ecc_top] Total Passed: %0d, Failed: %0d", pass_cnt, fail_cnt);
        if (fail_cnt > 0) $fatal(1);
        $finish;
    end
endmodule
