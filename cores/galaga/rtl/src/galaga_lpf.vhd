-- SPDX-License-Identifier: GPL-3.0-or-later
-- The low pass filter of the explosion sounds: the arithmetic of the MiSTer core's sound_lpf.vhd (kept beside this file as the reference of the test
-- sim/l2/tb_lpf.vhd, not built), sample for sample, but done step by step on one multiplier. The original computes everything in one clock and takes 4100 LUTs and
-- 14 DSP blocks per filter. The result comes 4 clocks later in each sample period of DIV clocks.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity galaga_lpf is
generic(DIV : integer := 384; R1, R2, R5, DT_OVER_C : integer := 1);
port(
	clock     : in std_logic;
	reset     : in std_logic;
	audio_in  : in std_logic_vector(9 downto 0);
	audio_out : out std_logic_vector(15 downto 0)
);
end galaga_lpf;

architecture rtl of galaga_lpf is
constant SCALE : integer := 8192;
constant K1 : integer := SCALE*DT_OVER_C/R1;
constant K5 : integer := SCALE*DT_OVER_C/R5;
constant K2 : integer := SCALE*DT_OVER_C/R2 + K1 - K5;
signal cnt    : integer range 0 to DIV-1 := 0;
signal uin    : signed(23 downto 0) := (others => '0');
signal u3, u4 : signed(23 downto 0) := (others => '0');
signal a      : signed(23 downto 0) := (others => '0');
signal b      : signed(15 downto 0) := (others => '0');
signal p, du3, acc : signed(39 downto 0) := (others => '0');
signal uout   : signed(23 downto 0) := (others => '0');
signal y      : std_logic_vector(15 downto 0) := (others => '0');

-- x / 8192, towards 0 as VHDL's integer division
function scaled(x : signed(39 downto 0)) return signed is
	variable t : signed(39 downto 0);
begin
	t := x;
	if x < 0 then t := x + (SCALE-1); end if;
	return resize(shift_right(t, 13), 24);
end function;
begin

audio_out <= y;

process (clock)
begin
	if rising_edge(clock) then
		if reset = '1' then
			cnt <= 0;
		else
			if cnt = DIV-1 then cnt <= 0; else cnt <= cnt + 1; end if;
			p <= a * b;
			case cnt is
				when 0 => uin <= signed(resize(unsigned(audio_in) - 256, 24));      -- 10 bits, wraps, as the original's (a constant part, which the filter takes out)
				          a <= u4 - u3; b <= to_signed(K5, 16);
				when 1 => a <= u3;  b <= to_signed(K2, 16);
				when 2 => du3 <= p; a <= u4;  b <= to_signed(K5, 16);
				when 3 => acc <= p; a <= uin; b <= to_signed(K1, 16);
				when 4 => acc <= acc + p;
				when 5 => acc <= acc + p;
				when 6 => u3 <= u3 + scaled(du3); u4 <= u4 - scaled(acc);
				when 7 => uout <= u4 - u3;
				when 8 =>
					if uout > 255 then y <= std_logic_vector(to_unsigned(511, 9)) & "0000000";
					elsif uout < -255 then y <= std_logic_vector(to_unsigned(1, 9)) & "0000000";
					else y <= std_logic_vector(resize(unsigned(uout + 256), 9)) & "0000000"; end if;
				when others => null;
			end case;
		end if;
	end if;
end process;

end architecture;
