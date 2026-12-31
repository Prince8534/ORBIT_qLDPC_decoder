set_param general.maxThreads 8
set part_name "xczu7ev-ffvc1156-2-e"
set proj_name "orbit_zcu104"
set proj_dir  "./zcu104_hw_build"
file mkdir $proj_dir

puts "=== Creating ZCU104 hardware project ==="
create_project -force $proj_name $proj_dir -part $part_name
set_property include_dirs [list ./rom] [current_fileset]

add_files -norecurse [list \
    "rtl/cyclic_shifter_2d.sv" \
    "rtl/check_node_unit_pipe.sv" \
    "rtl/error_node_lane.sv" \
    "rtl/orbit_top_mem_param.sv" \
    "rom/orbit_rom_144_12_12_mid.svh" \
    "rtl/orbit_axilite_wrapper.sv" \
    "rtl/orbit_axilite_bd_top.v" \
]
update_compile_order -fileset sources_1

puts "=== Creating Block Design: Zynq US+ MPSoC (250 MHz) + AXI-Lite + ORBIT ==="
create_bd_design "orbit_bd"
create_bd_cell -type ip -vlnv xilinx.com:ip:zynq_ultra_ps_e:* zynq_ps
set_property -dict [list \
    CONFIG.PSU__USE__M_AXI_GP0 {1} \
    CONFIG.PSU__USE__M_AXI_GP2 {0} \
    CONFIG.PSU__CRL_APB__PL0_REF_CTRL__FREQMHZ {250} \
    CONFIG.PSU__MAXIGP0__DATA_WIDTH {32} \
] [get_bd_cells zynq_ps]

create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:* axi_smc
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] [get_bd_cells axi_smc]
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:* ps_rst
create_bd_cell -type module -reference orbit_axilite_bd_top orbit_0

connect_bd_net [get_bd_pins zynq_ps/pl_clk0] [get_bd_pins zynq_ps/maxihpm0_fpd_aclk]
connect_bd_net [get_bd_pins zynq_ps/pl_clk0] [get_bd_pins ps_rst/slowest_sync_clk]
connect_bd_net [get_bd_pins zynq_ps/pl_clk0] [get_bd_pins axi_smc/aclk]
connect_bd_net [get_bd_pins zynq_ps/pl_clk0] [get_bd_pins orbit_0/s_axi_aclk]
connect_bd_net [get_bd_pins zynq_ps/pl_resetn0] [get_bd_pins ps_rst/ext_reset_in]
connect_bd_net [get_bd_pins ps_rst/peripheral_aresetn] [get_bd_pins axi_smc/aresetn]
connect_bd_net [get_bd_pins ps_rst/peripheral_aresetn] [get_bd_pins orbit_0/s_axi_aresetn]
connect_bd_intf_net [get_bd_intf_pins zynq_ps/M_AXI_HPM0_FPD] [get_bd_intf_pins axi_smc/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_smc/M00_AXI] [get_bd_intf_pins orbit_0/s_axi]

assign_bd_address
validate_bd_design
save_bd_design

set bd_file [get_files orbit_bd.bd]
make_wrapper -files $bd_file -top
add_files -norecurse "${proj_dir}/${proj_name}.gen/sources_1/bd/orbit_bd/hdl/orbit_bd_wrapper.v"
set_property top orbit_bd_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts "=== Running synthesis + implementation + bitstream ==="
launch_runs synth_1 -jobs 8
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
write_hw_platform -fixed -include_bit -force -file "${proj_dir}/${proj_name}.xsa"
puts "=== ZCU104 bitstream + XSA ready in $proj_dir ==="
