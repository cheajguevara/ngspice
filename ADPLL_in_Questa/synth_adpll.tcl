set source_dir [file dirname [file normalize [info script]]]
set output_dir [file join $source_dir vivado_out]
file mkdir $output_dir

read_verilog -sv [file join $source_dir adpll_top.sv]
read_xdc [file join $source_dir adpll_cmod_s7.xdc]

synth_design -top adpll_top -part xc7s25csga225-1

report_utilization -file [file join $output_dir utilization.rpt]
report_timing_summary -file [file join $output_dir timing_summary.rpt]
write_verilog -mode funcsim -force [file join $output_dir adpll_top_funcsim.v]
write_checkpoint -force [file join $output_dir adpll_top_synth.dcp]
