# Restricciones deliberadamente conservadoras para bring-up, no Fmax.
create_clock -name clk -period 100.0 [get_ports clk]
set_input_delay -clock clk 10.0 [get_ports {rst en}]
set_output_delay -clock clk 10.0 [get_ports {q[*]}]
