----------------------------------------------------------------------------------
-- Company: University of South Florida
-- Engineer: Marcos Pollan and Elan Berezovskiy
-- 
-- Create Date: 11/18/2026 07:27:09 PM
-- Design Name: 
-- Module Name: layer1 - Behavioral
-- Project Name: 
-- Target Devices: Zedboard
-- Tool Versions: 
-- Description: input layer (1) with the multiply accumulator 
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

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity layer1 is
    
    port ( 
        clk      : in STD_LOGIC;
        img      : in std_logic_vector(3 downto 0);
        layer1_start : in std_logic;
        l1_valid : out STD_LOGIC;
        -- output to drive RAM_h in testbench
        h_en     : out STD_LOGIC;
        h_we     : out STD_LOGIC;
        h_addr   : out STD_LOGIC_VECTOR(5 downto 0);
        h_di     : out unsigned(15 downto 0)
    );
    
end layer1;

architecture Behavioral of layer1 is
    type state_type is (IDLE, ADDR, READ_ROM, WRITE_RAM, MAC, CALC_H, DONE);
    signal state : state_type := IDLE;
    
    signal i : integer range 0 to 783 := 0; -- going through image pixels
    signal j : integer range 0 to 63 := 0;  -- going through h neurons
    --signal k : integer range 0 to 15 := 0;  -- going through the 16 images
    
    signal img_en : STD_LOGIC;
    signal img_addr : STD_LOGIC_VECTOR(3 downto 0);
    signal img_data : STD_LOGIC_VECTOR(783 downto 0);
    
    -- weight 1 rom signals
    signal w1_en : STD_LOGIC;
    signal w1_addr : STD_LOGIC_VECTOR(15 downto 0);
    signal w1_data : STD_LOGIC_VECTOR(7 downto 0);
    
    -- bias 1 rom signals
    signal b1_en : STD_LOGIC;
    signal b1_addr : STD_LOGIC_VECTOR(5 downto 0);
    signal b1_data : STD_LOGIC_VECTOR(31 downto 0);
    
begin

    imgrom : entity work.ROM_img(Behavioral)
        port map(
            clk => clk, 
            en => img_en, 
            addr => img_addr, 
            data => img_data
        );
        
    w1rom : entity work.ROM_w1(Behavioral)
        port map(
            clk => clk, 
            en => w1_en, 
            addr => w1_addr, 
            data => w1_data
        ); 
    
    b1rom : entity work.ROM_b1(Behavioral)
        port map(
            clk => clk, 
            en => b1_en, 
            addr => b1_addr, 
            data => b1_data
        );
        
    process(clk)
        variable acc : signed(15 downto 0); -- 16-bit data width worst case
        variable h_di_intermediate : signed(15 downto 0) := (others => '0');
    
    begin
        
        if rising_edge(clk) then
            -- FSM to access w1 and b1, multiply and accumulate, then store h neurons in RAM
            case state is
                when IDLE =>
                    w1_en    <= '0';
                    b1_en    <= '0';
                    h_en     <= '0';
                    h_we     <= '0';
                    img_en   <= '0';
                    if layer1_start = '1' then
                        img_addr <= img; -- image only gets loaded once before layer 1 begins
                        i <= 0;
                        j <= 0;
                        acc := (others => '0');
                        w1_en <= '1';
                        b1_en <= '1';
                        h_en <= '1';
                        h_we <= '0';
                        img_en <= '1';
                        l1_valid <= '0'; -- ensures l1_valid is 0 only when a new image starts so layer 2 ram signals function properly
                        state <= ADDR;
                    end if;
                    
                when ADDR =>
                    -- setup address for accessing w1 and b1
                    w1_addr <= std_logic_vector(to_unsigned(784*j + i, 16));
                    b1_addr <= std_logic_vector(to_unsigned(j, 6));
                    h_addr <= std_logic_vector(to_unsigned(j, 6));
                    
                    state <= READ_ROM;
                    
                when READ_ROM =>

                    state <= MAC;
                    
                when WRITE_RAM =>
                    
                    h_we <= '0';
                    
                    if j < 63 then
                        j <= j + 1;
                        state <= ADDR;
                    else
                        j <= 0;
                        state <= DONE;
                    end if;
                    
                when MAC =>
                    if img_data(i) = '1' then
                        acc := acc + resize(signed(w1_data), 16); -- sign extend w1_data to 16 bits
                    end if;
                    
                    if i < 783 then -- checking i here ensures all 783 nodes are considered and moves on to CALC_H
                        i <= i + 1;
                        state <= ADDR;
                    else
                        i <= 0;
                        state <= CALC_H;
                    end if;
                    
                when CALC_H =>                
                    h_di_intermediate := acc + signed(b1_data(15 downto 0)); -- b1_data should be loaded by now initially
                    acc := (others => '0');
                    
                    h_we <= '1';
                    
                    if (h_di_intermediate < 0) then
                        h_di <= (others => '0');
                    
                    else
                        h_di <= unsigned(h_di_intermediate);
                        
                    end if; 
                    h_di_intermediate := (others => '0');
                        
                    -- j <= j + 1; -- updating here will misalign values
                    state <= WRITE_RAM;
                    
                when DONE =>  -- store h in RAM
                    l1_valid <= '1'; -- sets layer 1 valid to 1. only reached if CALC_H completes     
                    w1_en    <= '0';
                    b1_en    <= '0';
                    h_en     <= '0';
                    h_we     <= '0';
                    img_en   <= '0';
                    
                    if layer1_start = '0' then -- prevent layer 1 from running again accidently
                        state <= IDLE;
                    end if;
            
            end case;
        end if;    
    end process;
          
                    
end Behavioral;
