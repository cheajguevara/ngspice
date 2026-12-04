# Vivado XSim GUI waveform setup script for ADPLL
# Usage (PowerShell):
#   & 'C:\Xilinx\2025.1\Vivado\bin\xsim.bat' --gui sim_pre\adpll_pre.wdb -tclbatch view_waves.tcl
# Or inside the XSim GUI Tcl Console:
#   source F:/ARM_EXP/ngspice/ADPLL_in_Questa/view_waves.tcl

create_wave_config "ADPLL_Clocks"

add_wave_divider "Testbench Clocks & Control"
add_wave /adpll_tb/i_rst
add_wave /adpll_tb/i_clk
add_wave /adpll_tb/o_locked
add_wave /adpll_tb/o_clk_4x

add_wave_divider "Internal MMCM Feedback & Output (adpll_top)"
add_wave /adpll_tb/dut/clkfb_mmcm
add_wave /adpll_tb/dut/clkfb_bufg
add_wave /adpll_tb/dut/clkout_mmcm
