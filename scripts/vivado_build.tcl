#
# Source this script from scripts directory

######## DEFINES
set top_module "xip_fpga"
set fpga_part "xc7a200tfbg484-1";
set coe_file_path "W25Q32BV_random.coe";
set abs_coe_file [file normalize $coe_file_path]


######## SOURCES
add_files {
  ../src/ip/bender/common_cells/src/cf_math_pkg.sv
  ../src/ip/bender/obi/src/obi_pkg.sv
  ../src/ip/bender/obi/src/obi_intf.sv
  ../src/rtl/vivado/xip_fpga_fsm.sv
  ../src/rtl/vivado/xip_fpga.sv
  ../src/rtl/xip.sv
}

add_files -fileset sim_1 ../src/fv/tb.sv

######## REF RAM
if {[get_ips -quiet ref_rom] eq ""} {
  create_ip -name blk_mem_gen -vendor xilinx.com -library ip -module_name ref_rom
}

set_property -dict [list \
  CONFIG.Memory_Type {Single_Port_RAM} \
  CONFIG.Write_Width_A {32} \
  CONFIG.Write_Depth_A {8192} \
  CONFIG.Read_Width_A {32} \
  CONFIG.Operating_Mode_A {WRITE_FIRST} \
  CONFIG.Load_Init_File {true} \
  CONFIG.Coe_File $abs_coe_file \
] [get_ips ref_rom]
generate_target all [get_ips ref_rom]

######## ILA
if {[get_ips -quiet ila_0] eq ""} {
  create_ip -name ila -vendor xilinx.com -library ip -module_name ila_0
}
set_property -dict [list \
  CONFIG.C_NUM_OF_PROBES {13} \
  CONFIG.C_DATA_DEPTH {65536} \
  CONFIG.C_PROBE0_WIDTH {32} \
  CONFIG.C_PROBE1_WIDTH {32} \
  CONFIG.C_PROBE2_WIDTH {1} \
  CONFIG.C_PROBE3_WIDTH {1} \
  CONFIG.C_PROBE4_WIDTH {4} \
  CONFIG.C_PROBE5_WIDTH {4} \
  CONFIG.C_PROBE6_WIDTH {1} \
  CONFIG.C_PROBE7_WIDTH {1} \
  CONFIG.C_PROBE8_WIDTH {8} \
  CONFIG.C_PROBE9_WIDTH {3} \
  CONFIG.C_PROBE10_WIDTH {1} \
  CONFIG.C_PROBE11_WIDTH {1} \
  CONFIG.C_PROBE12_WIDTH {32} \
] [get_ips ila_0]

######## MMCM
if {[get_ips -quiet clk_wiz_0] eq ""} {
  create_ip -name clk_wiz -vendor xilinx.com -library ip -module_name clk_wiz_0
}
set_property -dict [list CONFIG.PRIM_IN_FREQ {50.000} \
  CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {50.000} \
] [get_ips clk_wiz_0]
generate_target all [get_ips clk_wiz_0]

######## CONSTR
add_files -fileset constrs_1 [glob ./constr_a200_484.xdc]

######## Set Top
set_property top $top_module [current_fileset]
set_property top tb [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
