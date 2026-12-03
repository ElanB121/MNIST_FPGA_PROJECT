----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 11/30/2026 06:07:33 PM
-- Design Name: 
-- Module Name: layer2 - Behavioral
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

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity layer2 is
    Port ( 
        clk     : in std_logic;
        img     : in STD_LOGIC_VECTOR(3 downto 0);
        digit   : out std_logic_vector(3 downto 0);
        z_k     : out signed(31 downto 0);
        l2_done : out std_logic
    );
end layer2;

architecture Behavioral of layer2 is
    type state_type is (IDLE, L1, READ_CYCLE, ADDR, MAC, CALC_Z, DONE);
    signal state : state_type := L1;
    
    signal j : integer range 0 to 63 := 0;
    signal k : integer range 0 to 9 := 0;
    
    -- weight 2 rom signals
    signal w2_en : STD_LOGIC;
    signal w2_addr : STD_LOGIC_VECTOR(15 downto 0);
    signal w2_data : STD_LOGIC_VECTOR(7 downto 0);
    
    -- bias 2 rom signals
    signal b2_en : STD_LOGIC;
    signal b2_addr : STD_LOGIC_VECTOR(5 downto 0);
    signal b2_data : STD_LOGIC_VECTOR(31 downto 0);
    
        -- layer 1 driver signals
    signal l1_valid     : std_logic;
    signal l1_h_en      : std_logic;
    signal l1_h_we      : std_logic;
    signal l1_h_addr    : std_logic_vector(5 downto 0);
    signal l1_h_di      : unsigned(15 downto 0);
    
            -- layer 2 driver signals
    signal l2_h_en      : std_logic;
    signal l2_h_we      : std_logic;
    signal l2_h_addr    : std_logic_vector(5 downto 0);
    signal l2_h_do      : unsigned(15 downto 0);
    
    -- choose between l1 and l2 signals
    signal ram_en       : std_logic;
    signal ram_we       : std_logic;
    signal ram_addr     : std_logic_vector(5 downto 0);
    
begin 
    w2rom : entity work.ROM_w2(Behavioral)
        port map(
            clk => clk,
            en => w2_en, 
            addr => w2_addr, 
            data => w2_data
        ); 
    
    b2rom : entity work.ROM_b2(Behavioral)
        port map(
            clk => clk, 
            en => b2_en, 
            addr => b2_addr, 
            data => b2_data
        );
        
    layer1 : entity work.layer1(Behavioral)
        port map (
            clk       => clk,
            img       => img,
            l1_valid  => l1_valid,
            h_en      => l1_h_en,
            h_we      => l1_h_we, 
            h_addr    => l1_h_addr,
            h_di      => l1_h_di
        );
        
    -- swtich between l1 and tb signals based on l1_valid
    ram_en   <= l1_h_en when (l1_valid = '0') else l2_h_en;
    ram_we   <= l1_h_we when (l1_valid = '0') else '0';
    ram_addr <= l1_h_addr when (l1_valid = '0') else l2_h_addr;
        
    --instantiate RAM_h with muxed ram signals above
    hram : entity work.RAM_h(Behavioral)
        port map (
            clk  => clk,
            en   => ram_en,
            we   => ram_we,
            addr => ram_addr,
            di   => l1_h_di, -- only layer 1 writes
            do   => l2_h_do  -- only layer 2 reads
        );
        
    process(clk)
    variable acc : signed(31 downto 0);
    variable z_intermediate : signed(31 downto 0);
    variable argmax_z : signed(31 downto 0);
    variable k_max : std_logic_vector(3 downto 0);
    
    begin
        
        if rising_edge(clk) then
            -- FSM to access w1 and b1, multiply and accumulate, then store h neurons in RAM
            case state is
            
                when L1 =>
                    if l1_valid = '1' then
                        state <= IDLE;
                    else
                        state <= L1;
                    end if;
                
                when IDLE =>
                    j <= 0;
                    k <= 0;
                    w2_en <= '1';
                    b2_en <= '1';
                    l2_h_en <= '1';
                    l2_done <= '0';
                    
                    argmax_z := (others => '0');
                    k_max := (others => '0');
        
                    -- add condition to check if start = '1'
                    state <= ADDR;
                    
                when ADDR =>
                    -- setup address for accessing w1 and b1
                    w2_addr <= std_logic_vector(to_unsigned(64*k + j, 10));
                    b2_addr <= std_logic_vector(to_unsigned(k, 4));
                    l2_h_addr <= std_logic_vector(to_unsigned(j, 6));
                    
                    state <= READ_CYCLE;
                    
                when READ_CYCLE =>

                    state <= MAC;
                    
                when MAC =>
                    acc := acc + (signed(((31 downto 8 => w2_data(7)) & w2_data)) * signed(l2_h_do)); --sign extend w2_data to 32 bits
                    
                    if j < 63 then -- checking i here ensures all 783 nodes are considered and moves on to CALC_H
                        j <= j + 1;
                        state <= ADDR;
                    else
                        j <= 0;
                        state <= CALC_Z;
                    end if;
                    
                when CALC_Z =>                
                    z_intermediate := acc + signed(b2_data); -- b2_data should be loaded by now initially
                    acc := (others => '0');
                    
                    -- argmax(zk) function             
                    if (z_intermediate > argmax_z) then
                        argmax_z := z_intermediate;
                        k_max := std_logic_vector(to_unsigned(k, 4));
                    end if;
                        
                    k <= k + 1; 
                    
                    state <= ADDR;
                    
                when DONE =>
                    l2_done  <= '1'; -- sets layer 2 valid to 1. only reached if CALC_Z completes
                    digit    <= k_max;  
                    w2_en    <= '0';
                    b2_en    <= '0';
                    l2_h_en  <= '0';
                     
            end case;
            z_k <= z_intermediate; -- update output port
        end if;
        
    end process;
   
          
end Behavioral;
