----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/05/2026 07:15:58 PM
-- Design Name: 
-- Module Name: ROM_labels - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.std_logic_unsigned.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
library std;
use std.textio.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity ROM_labels is
    Port ( clk : in STD_LOGIC;
           en : in STD_LOGIC;
           addr : in STD_LOGIC_VECTOR (3 downto 0); -- 8-bit address to access the 256 elements in labels.mem
           data : out STD_LOGIC_VECTOR(3 downto 0)  -- 4-bit data width to hold 1 hex digit
       );
end ROM_labels;

architecture Behavioral of ROM_labels is

    type RomType is array (0 to 15) of std_logic_vector(3 downto 0);
    
    impure function InitRomFromFile (RomFileName : in string) return RomType is
        file RomFile : text is in RomFileName;
        variable RomFileLine : line;
        variable ROM : RomType;
    begin
        for I in RomType'range loop
            readline(RomFile, RomFileLine);
            hread(RomFileLine, ROM(I)); -- Read 1 hex digit from labels.mem (VHDL 2008)
        end loop;
        return ROM;
    end function;
    
    constant ROM : RomType := InitRomFromFile("labels.mem"); -- constant forces ROM behavior
    
begin
    process(clk)
    begin
        if rising_edge(clk) then
            if (en = '1') then
                data <= ROM(to_integer(unsigned(addr)));
            end if;
        end if;
    end process;

end Behavioral;
