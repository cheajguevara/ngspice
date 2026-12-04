set_property -dict {PACKAGE_PIN M9 IOSTANDARD LVCMOS33} [get_ports i_clk]
create_clock -period 83.333 -name ref_clk [get_ports i_clk]

set_property -dict {PACKAGE_PIN D2 IOSTANDARD LVCMOS33} [get_ports i_rst]
set_property -dict {PACKAGE_PIN L1 IOSTANDARD LVCMOS33} [get_ports o_clk_4x]
set_property -dict {PACKAGE_PIN E2 IOSTANDARD LVCMOS33} [get_ports o_locked]
