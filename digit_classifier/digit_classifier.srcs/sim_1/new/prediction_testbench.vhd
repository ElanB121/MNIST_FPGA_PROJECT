----------------------------------------------------------------------------------
-- Company: University of South Florida
-- Engineer: Marcos Pollan and Elan Berezovskiy
-- 
-- Create Date: 12/05/2026 11:26:53 AM
-- Design Name: 
-- Module Name: prediction_testbench - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: Testbench for checking layer 2 predictions against golden.csv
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

entity prediction_testbench is
--  Port ( );
end prediction_testbench;

architecture Behavioral of prediction_testbench is
    constant CLK_PERIOD : time := 10 ns;
    
    signal clk : std_logic := '0';
    
    signal l2_img     : std_logic_vector(3 downto 0);
    signal l2_digit   : std_logic_vector(3 downto 0);
    signal l2_l_match : std_logic;
    -- signal curr_z_k   : signed(31 downto 0);-- keep track of current and previous z_k values to compare to golden values
    --signal tb_z_k_valid : std_logic;
    signal tb_start_bt  : std_logic;
    signal tb_l2_done : std_logic;
    
    type GoldenType is array (0 to 15) of std_logic_vector(3 downto 0);

    impure function LoadGoldenDigits (FileName : in string) return GoldenType is
        file GoldenFile     : text open read_mode is FileName;
        variable GoldenLine : line;
        variable Ch         : character;
        variable CommaCount : integer;
        variable PredVal    : integer;
        variable Result     : GoldenType := (others => (others => '0'));
    begin
        -- skip header row
        if not endfile(GoldenFile) then
            readline(GoldenFile, GoldenLine);
        end if;
        
        for I in GoldenType'range loop
            exit when endfile(GoldenFile);
            readline(GoldenFile, GoldenLine);
            
            CommaCount := 0;
            PredVal    := 0;

            -- reach each character until second comma passed
            while GoldenLine'length > 0 loop
                read(GoldenLine, Ch);

                if Ch = ',' then
                    CommaCount := CommaCount + 1; -- keep track of commas
                elsif CommaCount = 2 then -- after two commas, the predicted digit is reached
                    if Ch >= '0' and Ch <= '9' then
                        PredVal := character'pos(Ch) - character'pos('0'); -- convert ASCII character into integer equivalent
                        exit;
                    end if;
                end if;
            end loop;

            Result(I) := std_logic_vector(to_unsigned(PredVal, 4));
        end loop;
        return Result;
    end function;

    constant GOLDEN_DIGIT : GoldenType := LoadGoldenDigits("golden.csv");
    
begin

    layer2 : entity work.layer2(Behavioral)
        port map (
            clk     => clk,
            start_bt => tb_start_bt,
            img     => l2_img,
            digit   => l2_digit,
            l_match => l2_l_match,
            --z_k     => curr_z_k,
            --z_k_valid => tb_z_k_valid,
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
        
        -- Check all 16 predicted digits
        
        for idx in 0 to 15 loop
            
            l2_img <= std_logic_vector(to_unsigned(idx, 4));
            tb_start_bt <= '1';
            
            for i in 0 to 9 loop
                wait until rising_edge(clk); -- pulse tb_start_bt for 10 cycle (for 5 ns debounce)
            end loop;
            tb_start_bt <= '0';
            
            wait until (tb_l2_done = '1') and rising_edge(clk); -- wait until layer 1 and 2 are done
            wait for 1 ns;
            
            if l2_digit /= GOLDEN_DIGIT(idx) then
                report "MISMATCH at logit " & integer'image(idx) &
                       " | Expected: " & integer'image(to_integer(unsigned(GOLDEN_DIGIT(idx)))) & 
                       " | Got: " & integer'image(to_integer(unsigned(l2_digit)))
                severity error;
                error_count := error_count + 1;
            end if;
            
            for i in 0 to 9 loop
                wait until rising_edge(clk); -- give start button 10 cycles for stability
            end loop;
            
        end loop;

        if error_count = 0 then
            report "TEST PASSED: All 10 digit predictions match the golden.csv file!" severity note;
        else
            report "TEST FAILED: Found " & integer'image(error_count) & " mismatches." severity failure;
        end if;

        wait; -- Stop simulation
    end process;

end Behavioral;

