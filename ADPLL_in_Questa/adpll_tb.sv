`timescale 1ns/1ps

module adpll_tb;
    parameter real CLKIN_PERIOD_NS = 83.333;

    localparam real EXPECTED_OUT_PERIOD_NS = CLKIN_PERIOD_NS / 4.0;
    localparam real EXPECTED_IN_FREQ_MHZ   = 1000.0 / CLKIN_PERIOD_NS;
    localparam real EXPECTED_OUT_FREQ_MHZ  = 1000.0 / EXPECTED_OUT_PERIOD_NS;
    localparam real PERIOD_TOLERANCE_NS    = 0.05;
    localparam int  POST_LOCK_WINDOWS      = 5;
    localparam int  CYCLES_PER_WINDOW      = 20;

    reg  i_clk = 1'b0;
    reg  i_rst = 1'b1;
    wire o_clk_4x;
    wire o_locked;

    real t_start;
    real t_end;
    real measured_period_ns;
    real measured_freq_mhz;
    real prev_freq_mhz;
    real freq_delta_mhz;
    real max_freq_delta_mhz;
    int  win;

    adpll_top #(
        .CLKIN_PERIOD_NS(CLKIN_PERIOD_NS)
    ) dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .o_clk_4x(o_clk_4x),
        .o_locked(o_locked)
    );

    always #(CLKIN_PERIOD_NS / 2.0) i_clk = ~i_clk;

    initial begin
        repeat (10) @(negedge i_clk);
        i_rst = 1'b0;

        fork
            begin
                wait (o_locked === 1'b1);
            end
            begin
                #250000;
                $fatal(1, "Timed out waiting for the MMCM LOCKED output.");
            end
        join_any
        disable fork;

        $display("INFO: Input clock period = %.3f ns (%.3f MHz), expected output = %.3f ns (%.3f MHz).",
                 CLKIN_PERIOD_NS, EXPECTED_IN_FREQ_MHZ, EXPECTED_OUT_PERIOD_NS, EXPECTED_OUT_FREQ_MHZ);

        max_freq_delta_mhz = 0.0;
        @(posedge o_clk_4x);
        for (win = 0; win < POST_LOCK_WINDOWS; win = win + 1) begin
            t_start = $realtime;
            repeat (CYCLES_PER_WINDOW) begin
                @(posedge o_clk_4x);
                assert (o_locked === 1'b1)
                    else $fatal(1, "o_locked dropped post-lock in window %0d at %0t.", win, $realtime);
            end
            t_end = $realtime;

            measured_period_ns = (t_end - t_start) / CYCLES_PER_WINDOW;
            measured_freq_mhz  = 1000.0 / measured_period_ns;

            assert ((measured_period_ns >= EXPECTED_OUT_PERIOD_NS - PERIOD_TOLERANCE_NS) &&
                    (measured_period_ns <= EXPECTED_OUT_PERIOD_NS + PERIOD_TOLERANCE_NS))
                else $fatal(1, "Window %0d: output period %.4f ns (%.4f MHz); expected %.4f ns (%.4f MHz) +/- %.3f ns.",
                            win, measured_period_ns, measured_freq_mhz,
                            EXPECTED_OUT_PERIOD_NS, EXPECTED_OUT_FREQ_MHZ, PERIOD_TOLERANCE_NS);

            if (win > 0) begin
                freq_delta_mhz = (measured_freq_mhz > prev_freq_mhz) ?
                                 (measured_freq_mhz - prev_freq_mhz) :
                                 (prev_freq_mhz - measured_freq_mhz);
                if (freq_delta_mhz > max_freq_delta_mhz)
                    max_freq_delta_mhz = freq_delta_mhz;

                assert (freq_delta_mhz <= 0.1)
                    else $fatal(1, "Window %0d: frequency changed post-lock (prev=%.4f MHz, curr=%.4f MHz, delta=%.4f MHz).",
                                win, prev_freq_mhz, measured_freq_mhz, freq_delta_mhz);
            end

            $display("  [Window %0d] period = %.4f ns | freq = %.4f MHz | locked = %b",
                     win, measured_period_ns, measured_freq_mhz, o_locked);
            prev_freq_mhz = measured_freq_mhz;
        end

        $display("PASS: MMCM locked and output frequency stable at %.4f MHz (max window-to-window delta = %.4f MHz).",
                 measured_freq_mhz, max_freq_delta_mhz);
        $finish;
    end
endmodule
