`timescale 1ns/1ps

module adpll_top #(
    parameter real CLKIN_PERIOD_NS = 83.333
) (
    input  wire i_clk,
    input  wire i_rst,
    output wire o_clk_4x,
    output wire o_locked
);

    // Keep the Spartan-7 MMCM VCO at 600 MHz for the supported 10/12 MHz inputs.
    localparam real MMCM_MULT_F =
        (CLKIN_PERIOD_NS >= 90.0) ? 60.0 : 50.0;
    localparam real MMCM_OUT_DIV_F =
        (CLKIN_PERIOD_NS >= 90.0) ? 15.0 : 12.5;

    wire clkfb_mmcm;
    wire clkfb_bufg;
    wire clkout_mmcm;

    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKIN1_PERIOD(CLKIN_PERIOD_NS),
        .CLKFBOUT_MULT_F(MMCM_MULT_F),
        .DIVCLK_DIVIDE(1),
        .CLKOUT0_DIVIDE_F(MMCM_OUT_DIV_F),
        .CLKOUT0_DUTY_CYCLE(0.5),
        .CLKOUT0_PHASE(0.0),
        .CLKFBOUT_PHASE(0.0),
        .STARTUP_WAIT("FALSE")
    ) u_mmcm (
        .CLKIN1(i_clk),
        .CLKFBIN(clkfb_bufg),
        .CLKFBOUT(clkfb_mmcm),
        .CLKOUT0(clkout_mmcm),
        .LOCKED(o_locked),
        .PWRDWN(1'b0),
        .RST(i_rst)
    );

    BUFG u_feedback_bufg (
        .I(clkfb_mmcm),
        .O(clkfb_bufg)
    );

    BUFG u_output_bufg (
        .I(clkout_mmcm),
        .O(o_clk_4x)
    );

endmodule
