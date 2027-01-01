-- galaga_lpf against the original lpf (sound_lpf.vhd): the same samples in, every output compared. DIV 16 keeps it short; the arithmetic does not depend on it.
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use ieee.math_real.all;
entity tb_lpf is generic(R1, R2, R5, DT : integer := 1; SEED : integer := 1; N : integer := 40000); end;
architecture t of tb_lpf is
	signal clk, rst : std_logic := '1'; signal x : std_logic_vector(9 downto 0) := (others => '0'); signal ya, yb : std_logic_vector(15 downto 0); signal done : boolean := false;
begin
	clk <= not clk after 5 ns when not done;
	a : entity work.lpf port map(clk, rst, 16, x, 1, R1, R2, DT, DT, R5, ya);
	b : entity work.galaga_lpf generic map(16, R1, R2, R5, DT) port map(clk, rst, x, yb);
	process
		variable s1, s2 : positive := SEED; variable r : real; variable v, hold, bad, moved : integer := 0; variable last : std_logic_vector(15 downto 0) := (others => '0');
	begin
		for i in 0 to 3 loop wait until falling_edge(clk); end loop; rst <= '0';
		for i in 1 to N loop
			-- noise, long levels and full swings, as the 4 bit outputs of the sound chip make them; a tenth uses the port's full range
			if hold = 0 then
				uniform(s1, s2, r); v := integer(floor(r * 16.0)) * 16; uniform(s1, s2, r);
				if r < 0.1 then uniform(s1, s2, r); v := integer(floor(r * 1024.0)); elsif r < 0.3 then v := 0; elsif r < 0.5 then v := 240; end if;
				uniform(s1, s2, r); if r < 0.05 then hold := 200; else hold := integer(floor(r * 12.0)); end if;
			else hold := hold - 1; end if;
			x <= std_logic_vector(to_unsigned(v, 10));
			for k in 1 to 16 loop wait until falling_edge(clk); end loop;      -- both have the result of the sample before by now
			if ya /= yb then bad := bad + 1; if bad < 4 then report "sample " & integer'image(i) & " differs" severity warning; end if; end if;
			if ya /= last then moved := moved + 1; end if; last := ya;
		end loop;
		report integer'image(N) & " samples, " & integer'image(moved) & " changes, " & integer'image(bad) & " different";
		assert bad = 0 and moved > N/20 severity failure; done <= true; wait;
	end process;
end;
