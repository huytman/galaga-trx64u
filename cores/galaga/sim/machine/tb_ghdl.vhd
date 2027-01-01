-- The machine in plain GHDL (no conversion): ROM download, then CPU 1's address and data at each of its clock enables, one line each,
-- to compare with the fast model.  Generics: ROMFILE, CLOCKS after reset.
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use std.textio.all;
entity tb_ghdl is generic (ROMFILE : string := "galaga.rom"; CLOCKS : integer := 60000); end entity;
architecture sim of tb_ghdl is
  signal clk, reset, dn_wr : std_logic := '0';
  signal dn_addr : std_logic_vector(15 downto 0) := (others => '0');
  signal dn_data : std_logic_vector(7 downto 0) := (others => '0');
begin
  dut : entity work.galaga port map (clock_18 => clk, reset => reset, service => '0', self_test => '0',
    coin1 => '0', start1 => '0', up1 => '0', down1 => '0', left1 => '0', right1 => '0', fire1 => '0',
    coin2 => '0', start2 => '0', up2 => '0', down2 => '0', left2 => '0', right2 => '0', fire2 => '0',
    dip_switch_a => x"F7", dip_switch_b => x"97", dn_addr => dn_addr, dn_data => dn_data, dn_wr => dn_wr,
    h_offset => "0000", v_offset => "0000", pause => '0', hs_address => x"0000", hs_data_in => x"00", hs_write => '0');
  process
    type cf is file of character; file f : cf open read_mode is ROMFILE; variable c : character; variable l : line;
    alias ena is << signal .tb_ghdl.dut.cpu1_ena : std_logic >>;
    alias a is << signal .tb_ghdl.dut.cpu1_addr : std_logic_vector(15 downto 0) >>;
    alias d is << signal .tb_ghdl.dut.cpu1_di : std_logic_vector(7 downto 0) >>;
    procedure tick is begin wait for 27 ns; clk <= '1'; wait for 28 ns; clk <= '0'; wait for 1 ns; end procedure;
  begin
    reset <= '1';
    for i in 0 to 43007 loop
      read(f, c); dn_addr <= std_logic_vector(to_unsigned(i, 16)); dn_data <= std_logic_vector(to_unsigned(character'pos(c), 8)); dn_wr <= '1'; tick;
    end loop;
    dn_wr <= '0'; for i in 1 to 100 loop tick; end loop; reset <= '0';
    for i in 1 to CLOCKS loop
      tick;
      if ena = '1' then hwrite(l, a); write(l, ' '); hwrite(l, d); writeline(output, l); end if;
    end loop;
    std.env.finish;
  end process;
end architecture;
