`timescale 1ns / 1ps

module tb_malu;
    reg          op;
    reg  [255:0] a, b;
    wire [255:0] result;

    ecc_malu dut (
        .op     (op),
        .a      (a),
        .b      (b),
        .result (result)
    );

    integer fd, rc, pass_cnt, fail_cnt;
    reg [255:0] exp_add, exp_sub;

    initial begin
        pass_cnt = 0;
        fail_cnt = 0;
        fd = $fopen("sim/vectors/malu_vectors.hex", "r");
        if (fd == 0) begin
            $display("ERROR: Cannot open sim/vectors/malu_vectors.hex");
            $finish;
        end

        while (!$feof(fd)) begin
            rc = $fscanf(fd, "%h %h %h %h\n", a, b, exp_add, exp_sub);
            if (rc == 4) begin
                op = 1'b0;
                #1;
                if (result === exp_add) pass_cnt = pass_cnt + 1;
                else begin
                    $display("FAIL ADD: a=%h b=%h got=%h exp=%h", a, b, result, exp_add);
                    fail_cnt = fail_cnt + 1;
                end

                op = 1'b1;
                #1;
                if (result === exp_sub) pass_cnt = pass_cnt + 1;
                else begin
                    $display("FAIL SUB: a=%h b=%h got=%h exp=%h", a, b, result, exp_sub);
                    fail_cnt = fail_cnt + 1;
                end
            end
        end

        $fclose(fd);
        $display("[tb_malu] Passed: %0d, Failed: %0d", pass_cnt, fail_cnt);
        if (fail_cnt > 0) $fatal(1);
        $finish;
    end
endmodule
