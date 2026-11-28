`timescale 1ns / 1ps

module tb_mod_inv;
    reg          clk, rst_n, start;
    reg  [255:0] a;
    wire [255:0] result;
    wire         done;

    ecc_mod_inv dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),
        .a      (a),
        .result (result),
        .done   (done)
    );

    always #5 clk = ~clk;

    integer fd, rc, pass_cnt, fail_cnt;
    reg [255:0] exp_res;

    initial begin
        clk = 0; rst_n = 0; start = 0; a = 0;
        pass_cnt = 0; fail_cnt = 0;
        #20 rst_n = 1;

        fd = $fopen("sim/vectors/mod_inv_vectors.hex", "r");
        if (fd == 0) begin
            $display("ERROR: Cannot open sim/vectors/mod_inv_vectors.hex");
            $finish;
        end

        while (!$feof(fd)) begin
            rc = $fscanf(fd, "%h %h\n", a, exp_res);
            if (rc == 2) begin
                @(negedge clk);
                start = 1;
                @(negedge clk);
                start = 0;
                wait(done == 1'b1);
                @(posedge clk);
                if (result === exp_res) begin
                    pass_cnt = pass_cnt + 1;
                end else begin
                    $display("FAIL INV: a=%h got=%h exp=%h", a, result, exp_res);
                    fail_cnt = fail_cnt + 1;
                end
            end
        end

        $fclose(fd);
        $display("[tb_mod_inv] Passed: %0d, Failed: %0d", pass_cnt, fail_cnt);
        if (fail_cnt > 0) $fatal(1);
        $finish;
    end
endmodule
