# synth.tcl --- C-c v t 直接运行的 Vivado batch 脚本示例
# 用法：M-x vivado-run-tcl-file 选择本文件（按当前的 vivado-default-part 修改器件）
set part "xc7z020clg484-1"
set top  "blink"

read_verilog -sv blink.sv
synth_design -top $top -part $part
report_utilization -file util.rpt
report_timing_summary -file timing.rpt
write_checkpoint -force post_synth.dcp

puts "== 综合完成：util.rpt / timing.rpt / post_synth.dcp =="
