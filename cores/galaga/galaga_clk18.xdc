# The machine's 18 MHz clock is its own domain: every signal in or out goes through a two-flop synchroniser, a toggle handshake whose data stands
# before the toggle, or a block RAM with a clock per port (galaga_romwin.v, galaga_rotw.v, galaga_audio.v, galaga_inputs.v, layer2_galaga.v).
set_clock_groups -asynchronous -group [get_clocks -of_objects [get_pins -hierarchical -filter {NAME =~ *u_clk18/pll/CLKOUT0}]]
