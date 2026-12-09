----------------------------------------------------------------------------------
-- Company: University of South Florida
-- Engineer: Marcos Pollan and Elan Berezovskiy
-- 
-- Create Date: 11/24/2026 01:25:22 PM
-- Design Name: 
-- Module Name: layer1_testbench - Behavioral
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
use IEEE.NUMERIC_STD.ALL;
use IEEE.STD_LOGIC_TEXTIO.ALL;
library STD;
use STD.TEXTIO.ALL;

entity layer1_testbench is
end layer1_testbench;

architecture testbench of layer1_testbench is

    -- Clock period definition (100 MHz)
    constant CLK_PERIOD : time := 10 ns;

    -- UUT signals
    signal clk          : std_logic := '0';
    
    -- layer 1 driver signals
    signal l1_h_en      : std_logic;
    signal l1_h_we      : std_logic;
    signal l1_h_addr    : std_logic_vector(5 downto 0);
    signal l1_h_di      : unsigned(15 downto 0);
    
    -- testbench signals
    signal tb_img       : std_logic_vector(3 downto 0) := (others => '0');
    signal tb_layer1_start : std_logic;
    signal tb_l1_valid  : std_logic := '0';
    signal tb_h_en      : std_logic := '0';
    signal tb_h_addr    : std_logic_vector(5 downto 0) := (others => '0');
    signal tb_h_do      : unsigned(15 downto 0);
    
    -- choose between l1 and tb signals
    signal ram_en       : std_logic;
    signal ram_we       : std_logic;
    signal ram_addr     : std_logic_vector(5 downto 0);

    -- Golden hidden neuron array
    type GoldenType is array (0 to 63) of unsigned(15 downto 0);

    impure function LoadGoldenFile (FileName : in string) return GoldenType is
        file GoldenFile     : text is in FileName;
        variable GoldenLine : line;
        variable TempVec    : std_logic_vector(31 downto 0); -- must be 32-bit becuase hread reads the MSB side first
        variable Result     : GoldenType := (others => (others => '0'));
    begin
        for I in GoldenType'range loop
            readline(GoldenFile, GoldenLine);
            hread(GoldenLine, TempVec); -- Reads the 8 hex digits from golden_img0_hidden.mem as std_logic_vector (SLV)
            Result(I) := unsigned(TempVec(15 downto 0)); -- convert 32-bit SLV to 16-bit SLV then 16-bit unsigned
        end loop;
        return Result;
    end function;

    constant GOLDEN_H : GoldenType := LoadGoldenFile("golden_img0_hidden.mem");

begin

    -- instantiate layer 1
    uut : entity work.layer1(Behavioral)
        port map (
            clk       => clk,
            img       => tb_img,
            layer1_start => tb_layer1_start,
            l1_valid  => tb_l1_valid,
            h_en      => l1_h_en,
            h_we      => l1_h_we,
            h_addr    => l1_h_addr,
            h_di      => l1_h_di
        );
        
    -- swtich between l1 and tb signals based on l1_valid
    ram_en   <= l1_h_en when (tb_l1_valid = '0') else tb_h_en;
    ram_we   <= l1_h_we when (tb_l1_valid = '0') else '0';
    ram_addr <= l1_h_addr when (tb_l1_valid = '0') else tb_h_addr;
        
    --instantiate RAM_h with muxed ram signals above
    uut1 : entity work.RAM_h(Behavioral)
        port map (
            clk  => clk,
            en   => ram_en,
            we   => ram_we,
            addr => ram_addr,
            di   => l1_h_di, -- only layer 1 writes
            do   => tb_h_do  -- only testbench reads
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
        tb_layer1_start <= '1';
        -- Wait until layer1 finishes computing all 64 neurons
        wait until tb_l1_valid = '1'; -- and rising_edge(clk);
        tb_layer1_start <= '0';
        -- 0017 being in tb_h_do is not a problem because the ram just needs to wait another cycle to update properly
        tb_h_en <= '1';
        
        report "Layer 1 computation complete. Starting RAM_h golden comparison...";

        -- Sweep all 64 hidden neuron addresses
        for idx in 0 to 63 loop
            tb_h_addr <= std_logic_vector(to_unsigned(idx, 6));
            
            -- RAM_h has a 1-cycle synchronous read latency
            wait until rising_edge(clk);
            wait for 1 ns; -- Let output signal settle after clock edge

            if tb_h_do /= GOLDEN_H(idx) then
                report "MISMATCH at neuron " & integer'image(idx) &
                       " | Expected: " & integer'image(to_integer(GOLDEN_H(idx))) &
                       " (0x" & to_hstring(GOLDEN_H(idx)) & ")" & 
                       " | Got: " & integer'image(to_integer(tb_h_do)) &
                       " (0x" & to_hstring(tb_h_do) & ")"
                severity error;
                error_count := error_count + 1;
            end if;
        end loop;

        if error_count = 0 then
            report "TEST PASSED: All 64 h values match the golden .mem file!" severity note;
            -- there should be 17 '0' results
        else
            report "TEST FAILED: Found " & integer'image(error_count) & " mismatches." severity failure;
        end if;

        wait; -- Stop simulation
    end process;

end testbench;
