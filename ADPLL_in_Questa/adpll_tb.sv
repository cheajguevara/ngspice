`timescale 1ns / 1ps

// ============================================================================
// 1. All-Digital PLL (ADPLL) Top Module (10 MHz Ref -> 40 MHz Out)
// ============================================================================
module adpll #(
    parameter int DIV_N = 4,          // Multiplication factor (4x -> 40 MHz)
    parameter int KP    = 4,          // Proportional gain (damping, like R1)
    parameter int KI    = 1           // Integral gain (memory, like C1)
)(
    input  logic        ref_clk,      // 10 MHz reference clock
    input  logic        rst_n,        // Active-low reset
    output logic        dco_clk,      // 40 MHz locked output clock
    output logic        div_clk,      // 10 MHz feedback clock
    output logic [15:0] dco_word_out, // Digital equivalent of V(vctrl)
    output logic        locked        // Lock indicator flag
);

    // Internal signals
    logic signed [7:0]  phase_err;
    logic signed [15:0] integrator;
    logic signed [15:0] dco_word;
    logic [7:0]         div_cnt;
    logic [3:0]         lock_cnt;

    // ------------------------------------------------------------------------
    // Block A: Frequency Divider (Divide-by-4 Counter)
    // ------------------------------------------------------------------------
    always_ff @(posedge dco_clk or negedge rst_n) begin
        if (!rst_n) begin
            div_cnt <= 8'd0;
            div_clk <= 1'b0;
        end else begin
            if (div_cnt == (DIV_N/2 - 1)) begin
                div_cnt <= 8'd0;
                div_clk <= ~div_clk;
            end else begin
                div_cnt <= div_cnt + 8'd1;
            end
        end
    end

    // ------------------------------------------------------------------------
    // Block B: Digital Phase Detector (Edge-Arrival Comparator)
    // ------------------------------------------------------------------------
    realtime t_ref, t_div;
    logic    ref_seen, div_seen;

    always @(posedge ref_clk or negedge rst_n) begin
        if (!rst_n) begin
            t_ref    <= 0.0;
            ref_seen <= 1'b0;
        end else begin
            t_ref    <= $realtime;
            ref_seen <= 1'b1;
        end
    end

    always @(posedge div_clk or negedge rst_n) begin
        if (!rst_n) begin
            t_div    <= 0.0;
            div_seen <= 1'b0;
        end else begin
            t_div    <= $realtime;
            div_seen <= 1'b1;
        end
    end

    // Sample phase error on every reference clock cycle (0.5 ns TDC resolution)
    always_ff @(posedge ref_clk or negedge rst_n) begin
        if (!rst_n) begin
            phase_err <= 8'sd0;
        end else if (ref_seen && div_seen) begin
            real dt_ns;
            int  err_steps;
            dt_ns     = (t_div - t_ref);
            err_steps = int'(dt_ns * 2.0);

            if (err_steps > 32)       phase_err <= 8'sd32;
            else if (err_steps < -32) phase_err <= -8'sd32;
            else                      phase_err <= err_steps[7:0];
        end
    end

    // ------------------------------------------------------------------------
    // Block C: Digital PI Loop Filter (Replaces R1 + C1)
    // ------------------------------------------------------------------------
    always_ff @(posedge ref_clk or negedge rst_n) begin
        if (!rst_n) begin
            integrator <= 16'sd100; // Start slow (~10 MHz)
            dco_word   <= 16'sd100;
            lock_cnt   <= 4'd0;
            locked     <= 1'b0;
        end else begin
            integrator <= integrator + (KI * phase_err);
            dco_word   <= integrator + (KP * phase_err);

            if (phase_err >= -1 && phase_err <= 1) begin
                if (lock_cnt < 4'd8) lock_cnt <= lock_cnt + 4'd1;
                else                 locked   <= 1'b1;
            end else begin
                lock_cnt <= 4'd0;
                locked   <= 1'b0;
            end
        end
    end

    assign dco_word_out = dco_word;

    // ------------------------------------------------------------------------
    // Block D: Digitally Controlled Oscillator (DCO)
    // ------------------------------------------------------------------------
    real dco_freq_mhz;
    real dco_half_period_ns;

    always_comb begin
        if (^dco_word === 1'bx || dco_word < 16'sd50)
            dco_freq_mhz = 10.0;
        else if (dco_word > 16'sd1000)
            dco_freq_mhz = 100.0;
        else
            dco_freq_mhz = real'(dco_word) * 0.1; // 400 * 0.1 MHz = 40.0 MHz

        dco_half_period_ns = 500.0 / dco_freq_mhz;
    end

    initial begin
        dco_clk = 1'b0;
        forever begin
            #(dco_half_period_ns) dco_clk = ~dco_clk;
        end
    end

endmodule


// ============================================================================
// 2. QuestaSim Testbench with Frequency Assertions (Before & After Lock)
// ============================================================================
module adpll_tb;
    logic        ref_clk;
    logic        rst_n;
    logic        dco_clk;
    logic        div_clk;
    logic [15:0] dco_word_out;
    logic        locked;

    adpll #(
        .DIV_N(4),
        .KP(4),
        .KI(1)
    ) dut (
        .ref_clk      (ref_clk),
        .rst_n        (rst_n),
        .dco_clk      (dco_clk),
        .div_clk      (div_clk),
        .dco_word_out (dco_word_out),
        .locked       (locked)
    );

    // Generate 10 MHz Reference Clock (Period = 100 ns)
    initial begin
        ref_clk = 1'b0;
        forever #50.0 ref_clk = ~ref_clk;
    end

    // ------------------------------------------------------------------------
    // SystemVerilog Assertions (SVA): Verify 10 MHz -> 40 MHz Transition
    // ------------------------------------------------------------------------
    // Sequence helper: captures current $realtime and checks next rising edge period
    sequence s_check_period(real target_ns, real tol_ns);
        realtime t_start;
        (1'b1, t_start = $realtime) ##1
        (($realtime - t_start >= (target_ns - tol_ns)) &&
         ($realtime - t_start <= (target_ns + tol_ns)));
    endsequence

    // Assertion 1 (Before Lock): Check 2 cycles right after reset release -> 10 MHz (100 ns)
    property p_before_lock_10mhz;
        @(posedge dco_clk) disable iff (!rst_n)
        $rose(rst_n) |-> s_check_period(100.0, 5.0)[*2];
    endproperty

    a_before_lock_10mhz: assert property (p_before_lock_10mhz)
        $info("[SVA PASS @ %0t ns] Pre-lock DCO frequency confirmed at ~10 MHz (Period ~100 ns)", $time);
    else
        $error("[SVA FAIL @ %0t ns] Pre-lock DCO frequency is NOT 10 MHz!", $time);

    // Assertion 2 (After Lock): Check ONLY 5 cycles after locked rises -> 40 MHz (25 ns)
    property p_after_lock_40mhz;
        @(posedge dco_clk) disable iff (!rst_n)
        $rose(locked) |-> s_check_period(25.0, 1.0)[*5];
    endproperty

    a_after_lock_40mhz: assert property (p_after_lock_40mhz)
        $info("[SVA PASS @ %0t ns] Post-lock DCO frequency confirmed at 40 MHz (Period = 25 ns) for 5 cycles!", $time);
    else
        $error("[SVA FAIL @ %0t ns] Post-lock DCO frequency deviated from 40 MHz!", $time);

    // ------------------------------------------------------------------------
    // Stimulus & Monitoring
    // ------------------------------------------------------------------------
    initial begin
        $display("=== Starting ADPLL Simulation (10 MHz Ref -> 40 MHz Target) ===");
        rst_n = 1'b0;
        #220;
        rst_n = 1'b1;

        #5000;
        $display("=== Simulation Complete | Final DCO_WORD = %0d (Target = 400) | Locked = %0b ===",
                 dco_word_out, locked);
        $stop;
    end

    always begin
        #500;
        $display("Time = %6.1f ns | phase_err = %3d | dco_word = %4d | locked = %0b",
                 $time, dut.phase_err, dco_word_out, locked);
    end

endmodule

/*
vlog -sv adpll_tb.sv
vsim -voptargs=+acc -assertdebug work.adpll_tb
add wave -radix unsigned /adpll_tb/dco_word_out
add wave /adpll_tb/locked /adpll_tb/ref_clk /adpll_tb/div_clk /adpll_tb/dco_clk
add wave /adpll_tb/a_before_lock_10mhz /adpll_tb/a_after_lock_40mhz
run 5500ns
wave zoom full

Right-click dco_word_out in the Wave window and choose Format -> Analog (automatic) to watch the digital control word climb from 100 and lock right at 400

*/