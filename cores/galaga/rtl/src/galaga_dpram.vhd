-- galaga_dpram (not "dpram", a unit of the host has that name in the same library): the ports and generics of the MiSTer core's dpram.vhd (there a wrapper around Intel's altsyncram),
-- here a wrapper around galaga_tdpram.v, which Vivado maps to block RAM.
library ieee;
use ieee.std_logic_1164.all;

entity galaga_dpram is
	generic (
		addr_width_g : integer := 8;
		data_width_g : integer := 8
	);
	port (
		address_a : in  std_logic_vector(addr_width_g-1 downto 0);
		address_b : in  std_logic_vector(addr_width_g-1 downto 0);
		clock_a   : in  std_logic := '1';
		clock_b   : in  std_logic;
		data_a    : in  std_logic_vector(data_width_g-1 downto 0);
		data_b    : in  std_logic_vector(data_width_g-1 downto 0) := (others => '0');
		enable_a  : in  std_logic := '1';
		enable_b  : in  std_logic := '1';
		wren_a    : in  std_logic := '0';
		wren_b    : in  std_logic := '0';
		q_a       : out std_logic_vector(data_width_g-1 downto 0);
		q_b       : out std_logic_vector(data_width_g-1 downto 0)
	);
end galaga_dpram;

architecture rtl of galaga_dpram is
	component galaga_tdpram
		generic (
			AW : integer := 8;
			DW : integer := 8
		);
		port (
			clk_a  : in  std_logic;
			en_a   : in  std_logic;
			we_a   : in  std_logic;
			addr_a : in  std_logic_vector(AW-1 downto 0);
			d_a    : in  std_logic_vector(DW-1 downto 0);
			q_a    : out std_logic_vector(DW-1 downto 0);
			clk_b  : in  std_logic;
			en_b   : in  std_logic;
			we_b   : in  std_logic;
			addr_b : in  std_logic_vector(AW-1 downto 0);
			d_b    : in  std_logic_vector(DW-1 downto 0);
			q_b    : out std_logic_vector(DW-1 downto 0)
		);
	end component;
begin
	u_ram : galaga_tdpram
		generic map (AW => addr_width_g, DW => data_width_g)
		port map (
			clk_a => clock_a, en_a => enable_a, we_a => wren_a, addr_a => address_a, d_a => data_a, q_a => q_a,
			clk_b => clock_b, en_b => enable_b, we_b => wren_b, addr_b => address_b, d_b => data_b, q_b => q_b
		);
end rtl;
