----------------------------------------------------------------------------------
-- Company: University of South Florida
-- Engineer: Marcos Pollan and Elan Berezovskiy
-- 
-- Create Date: 11/30/2026 06:07:33 PM
-- Design Name: 
-- Module Name: layer2 - Behavioral
-- Project Name: 
-- Target Devices: Zedboard
-- Tool Versions: 
-- Description: Computes z_k logits and outputs final predicted digit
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
        start_bt   : in std_logic;
        img     : in STD_LOGIC_VECTOR(3 downto 0);
        --layer1_start : out std_logic; -- remove for bitstream (now signal)
        digit   : out std_logic_vector(3 downto 0);
        l_match : out std_logic;
        --z_k     : out signed(31 downto 0); -- remove for bitstream
        --z_k_valid : out std_logic; -- remove for bitstream
        l2_done : out std_logic;
        result_valid : out std_logic
    );
end layer2;

architecture Behavioral of layer2 is
    type state_type is (START, IDLE, WAIT_L1, L1, READ_CYCLE, ADDR, MAC, CALC_Z, DONE);
    signal state : state_type := START;
    
    signal j : integer range 0 to 63 := 0;
    signal k : integer range 0 to 9 := 0;
    
    -- weight 2 rom signals
    signal w2_en : STD_LOGIC;
    signal w2_addr : STD_LOGIC_VECTOR(9 downto 0);
    signal w2_data : STD_LOGIC_VECTOR(7 downto 0);
    
    -- bias 2 rom signals
    signal b2_en : STD_LOGIC;
    signal b2_addr : STD_LOGIC_VECTOR(3 downto 0);
    signal b2_data : STD_LOGIC_VECTOR(31 downto 0);
    
    -- labels rom signals
    signal label_en : std_logic;
    signal label_addr : std_logic_vector(3 downto 0);
    signal label_data : std_logic_vector(3 downto 0);
    
        -- layer 1 driver signals
    signal layer1_start     : std_logic;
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
    
    -- debouncer signals
    signal btn_sync       : std_logic_vector(1 downto 0) := "00";
    signal btn_stable     : std_logic := '0';
    signal btn_prev       : std_logic := '0';
    signal start_pulse    : std_logic := '0';
    signal debounce_cnt   : integer range 0 to 2_000_000 := 0; -- holds for 20 ms at 100 MHz
    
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

    labelrom : entity work.ROM_labels(Behavioral)
        port map(
            clk => clk, 
            en => label_en, 
            addr => label_addr, 
            data => label_data
        );
        
    layer1 : entity work.layer1(Behavioral)
        port map (
            clk       => clk,
            img       => img,
            layer1_start => layer1_start,
            l1_valid  => l1_valid,
            h_en      => l1_h_en,
            h_we      => l1_h_we, 
            h_addr    => l1_h_addr,
            h_di      => l1_h_di
        );
        
    -- swtich between l1 and l2 signals based on l1_valid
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
    
    -- start button debounser process (will debounce for 20 ms at 100 MHz))
    process(clk)
    begin
        if rising_edge(clk) then
            btn_sync <= btn_sync(0) & start_bt; -- 2-bit sync prevents instability (shift register)

            if btn_sync(1) /= btn_stable then
                if debounce_cnt < 5 then -- 20 ms counter (switch to 5 for simulation)
                    debounce_cnt <= debounce_cnt + 1;
                else
                    btn_stable   <= btn_sync(1);
                    debounce_cnt <= 0;
                end if;
            else
                debounce_cnt <= 0;
            end if;

            btn_prev    <= btn_stable;
            start_pulse <= btn_stable and (not btn_prev); -- '1' for exact 1 clock cycle on press
        end if;
    end process;
        
    process(clk)
    variable acc : signed(31 downto 0);
    variable z_intermediate : signed(31 downto 0);
    variable argmax_z : signed(31 downto 0);
    variable k_max : std_logic_vector(3 downto 0);
    
    begin
        
        if rising_edge(clk) then
            -- FSM to access w2 and b2, multiply and accumulate, then calculate z_k logits
            case state is
                when START => -- define signals from beginning
                    l2_done <= '0'; -- only pulse l2_done for 1 cycle
                    if start_pulse = '1' then -- on for one cycle and debounced
                        --z_k <= (others => '1'); -- define z_k to a sentinel value initially (for testing)
                        --z_k_valid <='0';        -- define z_k_valid to 0 intitially (for testing)
                        digit <= "0000";        -- define digit to 0 all LEDs off
                        result_valid <= '0';    -- result is valid until new image starts
                        l_match <= '0';
                        label_addr <= img;
                        layer1_start <= '1';
                        state <= WAIT_L1;
                    end if;
                    
                when WAIT_L1 => -- must wait for l1_valid to drop to 0 before starting
                
                    if l1_valid = '0' then
                        state <= L1;
                    end if;
                    
                when L1 => -- calculate h neurons and store in RAM
                    if l1_valid = '1' then
                        layer1_start <= '0'; -- stop layer 1 from running again once done
                        state <= IDLE;
                    end if;
                
                when IDLE => -- Initialize signals for Layer 2
                    j <= 0;
                    k <= 0;
                    w2_en <= '1';
                    b2_en <= '1';
                    label_en <= '1';
                    l2_h_en <= '1';
                    
                    acc := (others => '0'); -- initialize acc to 0 to prevent undefined logit 0
                    argmax_z := X"80000000"; -- initialize argmax to lowest possible number
                    k_max := (others => '0');
        
                    state <= ADDR;
                    
                when ADDR => -- Calculate addresses for w2 weights, b2 biases and h neurons,
                    -- setup address for accessing w1 and b1
                    w2_addr <= std_logic_vector(to_unsigned(64*k + j, 10));
                    b2_addr <= std_logic_vector(to_unsigned(k, 4));
                    l2_h_addr <= std_logic_vector(to_unsigned(j, 6));
                    --z_k_valid <= '0'; -- only pulse z_k_valid for one cycle (for testing)
                    
                    state <= READ_CYCLE;
                    
                when READ_CYCLE => -- One cycle to allow w2, b2, and h data to update

                    state <= MAC;
                    
                when MAC => -- Accumulate the product of w2 weight and h neuron
                    acc := acc + resize(signed(w2_data) * signed('0' & l2_h_do), 32); -- sign extend the product of w2_data and positive l2_h_do to 32 bits
                    
                    if j < 63 then -- checking j here ensures all 64 neurons are considered and moves on to CALC_Z
                        j <= j + 1;
                        state <= ADDR;
                    else
                        j <= 0;
                        state <= CALC_Z;
                    end if;
                    
                when CALC_Z => -- Add b2 bias to final accumulated product to calculate z_k
                    z_intermediate := acc + signed(b2_data); -- b2_data should be loaded by now initially
                    acc := (others => '0');
                    --z_k <= z_intermediate; -- update output port (for testing)
                    --z_k_valid <= '1';      -- z_k is now valid (for testing)
                    
                    -- argmax(zk) function             
                    if (z_intermediate > argmax_z) then 
                        argmax_z := z_intermediate;
                        k_max := std_logic_vector(to_unsigned(k, 4));
                    end if;
                        
                    if k < 9 then -- checking k here ensures all 10 logits are calculated and moves on to DONE
                        k <= k + 1;
                        state <= ADDR;
                    else
                        k <= 0;
                        state <= DONE;
                    end if;
                    
                when DONE => -- Outputs final predicted digit, l2_done signal, and result_valid signal to confirm completion
                    l2_done  <= '1'; -- sets layer 2 valid to 1. only reached if CALC_Z completes
                    result_valid <= '1';
                    digit    <= k_max;
                    if k_max = label_data then
                        l_match <= '1';
                    else
                        l_match <= '0';
                    end if;  
                    --z_k_valid <= '0';
                    w2_en    <= '0';
                    b2_en    <= '0';
                    label_en <= '0';
                    l2_h_en  <= '0';
                    state <= START;
                     
            end case;
            
        end if;
        
    end process;
   
          
end Behavioral;
