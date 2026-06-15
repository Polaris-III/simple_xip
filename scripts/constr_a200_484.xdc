# A200
set_property BITSTREAM.CONFIG.CONFIGRATE 50 [current_design]

set_property PACKAGE_PIN W19 [get_ports CLK]
set_property IOSTANDARD LVCMOS33 [get_ports CLK]

set_property PACKAGE_PIN Y6 [get_ports RSTN]
set_property IOSTANDARD LVCMOS33 [get_ports RSTN]

###
set_property PACKAGE_PIN H22 [get_ports {IO[0]}]
set_property PACKAGE_PIN J22 [get_ports {SCK}]
set_property PACKAGE_PIN H18 [get_ports {IO[3]}]
set_property PACKAGE_PIN H17 [get_ports {CSN}]
set_property PACKAGE_PIN K22 [get_ports {IO[1]}]
set_property PACKAGE_PIN K21 [get_ports {IO[2]}]

set_property IOSTANDARD LVCMOS33 [get_ports {IO[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {SCK}]
set_property IOSTANDARD LVCMOS33 [get_ports {IO[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {CSN}]
set_property IOSTANDARD LVCMOS33 [get_ports {IO[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {IO[2]}]

###
create_clock -period 40 [get_ports {SCK}]
set_input_delay -max -clock SCK 0.5 [get_ports IO[0]]
set_input_delay -max -clock SCK 0.5 [get_ports IO[1]]
set_input_delay -max -clock SCK 0.5 [get_ports IO[2]]
set_input_delay -max -clock SCK 0.5 [get_ports IO[3]]
set_input_delay -min -clock SCK 0.2 [get_ports IO[0]]
set_input_delay -min -clock SCK 0.2 [get_ports IO[1]]
set_input_delay -min -clock SCK 0.2 [get_ports IO[2]]
set_input_delay -min -clock SCK 0.2 [get_ports IO[3]]

set_output_delay -max -clock SCK 0.5 [get_ports IO[0]]
set_output_delay -max -clock SCK 0.5 [get_ports IO[1]]
set_output_delay -max -clock SCK 0.5 [get_ports IO[2]]
set_output_delay -max -clock SCK 0.5 [get_ports IO[3]]
set_output_delay -min -clock SCK 0.2 [get_ports IO[0]]
set_output_delay -min -clock SCK 0.2 [get_ports IO[1]]
set_output_delay -min -clock SCK 0.2 [get_ports IO[2]]
set_output_delay -min -clock SCK 0.2 [get_ports IO[3]]

