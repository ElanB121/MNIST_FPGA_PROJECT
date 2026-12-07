----------------------------------------------------------------------------------
-- Company: University of South Florida
-- Engineer: Marcos Pollan and Elan Berezovskiy
-- 
-- Create Date: 12/02/2026 07:00:23 PM
-- Design Name: 
-- Module Name: layer2_testbench - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: Testbench for checking all 10 logits against golden_img0_logits.mem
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
use IEEE.NUMERIC_STD.ALL;
use IEEE.STD_LOGIC_TEXTIO.ALL;
library STD;
use STD.TEXTIO.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity layer2_testbench is
--  Port ( );
end layer2_testbench;

architecture Behavioral of layer2_testbench is
    constant CLK_PERIOD : time := 10 ns;
    
    signal clk : std_logic := '0';
    
    signal l2_img     : std_logic_vector(3 downto 0);
    signal l2_digit   : std_logic_vector(3 downto 0);
    signal curr_z_k   : signed(31 downto 0);-- keep track of current and previous z_k values to compare to golden values
    signal tb_z_k_valid : std_logic;
    signal tb_start_bt  : std_logic;
    signal tb_l2_done : std_logic;
    
    type GoldenType is array (0 to 9) of signed(31 downto 0);

    impure function LoadGoldenFile (FileName : in string) return GoldenType is
        file GoldenFile     : text is in FileName;
        variable GoldenLine : line;
        variable TempVec    : std_logic_vector(31 downto 0); -- must be 32-bit becuase hread reads the MSB side first
        variable Result     : GoldenType := (others => (others => '0'));
    begin
        for I in GoldenType'range loop
            readline(GoldenFile, GoldenLine);
            hread(GoldenLine, TempVec); -- Reads the 8 hex digits from golden_img0_hidden.mem as std_logic_vector (SLV)
            Result(I) := signed(TempVec); -- convert 32-bit SLV to 16-bit SLV then 16-bit unsigned
        end loop;
        return Result;
    end function;

    constant GOLDEN_LOGIT : GoldenType := LoadGoldenFile("golden_img0_logits.mem");
    
begin

    layer2 : entity work.layer2(Behavioral)
        port map (
            clk     => clk,
            start_bt => tb_start_bt,
            img     => l2_img,
            digit   => l2_digit,
            z_k     => curr_z_k,
            z_k_valid => tb_z_k_valid,
            l2_done => tb_l2_done
        );
        
    -- Clock generation
    clk_process : process
    begin
        clk <= '0';
        wait for CLK_PERIOD / 2;
        clk <= '1';
        wait for CLK_PERIOD / 2;
    end process;

    -- Stimulus and verification process
    verify_process : process
        variable error_count : integer := 0;
        
    begin
        l2_img <= (others => '0');
        tb_start_bt <= '1';
        for i in 0 to 9 loop
            wait until rising_edge(clk);
        end loop;
        tb_start_bt <= '0';
        
        -- Check all 10 logit values
        
        for idx in 0 to 9 loop
        
            wait until (tb_z_k_valid = '1') and rising_edge(clk);
            wait for 1 ns;
            
            if curr_z_k /= GOLDEN_LOGIT(idx) then
                report "MISMATCH at logit " & integer'image(idx) &
                       " | Expected: " & integer'image(to_integer(GOLDEN_LOGIT(idx))) &
                       " (0x" & to_hstring(GOLDEN_LOGIT(idx)) & ")" & 
                       " | Got: " & integer'image(to_integer(curr_z_k)) &
                       " (0x" & to_hstring(curr_z_k) & ")"
                severity error;
                error_count := error_count + 1;
            end if;
            
        end loop;

        if error_count = 0 then
            report "TEST PASSED: All 10 logit values match the golden.mem file!" severity note;
        else
            report "TEST FAILED: Found " & integer'image(error_count) & " mismatches." severity failure;
        end if;

        wait; -- Stop simulation
    end process;

end Behavioral;
