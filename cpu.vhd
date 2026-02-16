-- cpu.vhd: Simple 8-bit CPU (BrainFuck interpreter)
-- Copyright (C) 2025 Brno University of Technology,
--                    Faculty of Information Technology
-- Author(s): Nela Cedidlová <xcedidn00 AT stud.fit.vutbr.cz>
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;

-- ----------------------------------------------------------------------------
--                        Entity declaration
-- ----------------------------------------------------------------------------
entity cpu is
 port (
   CLK   : in std_logic;  -- hodinovy signal
   RESET : in std_logic;  -- asynchronni reset procesoru
   EN    : in std_logic;  -- povoleni cinnosti procesoru

   -- synchronni pamet RAM
   DATA_ADDR  : out std_logic_vector(12 downto 0); -- adresa do pameti
   DATA_WDATA : out std_logic_vector(7 downto 0); -- mem[DATA_ADDR] <- DATA_WDATA pokud DATA_EN='1'
   DATA_RDATA : in std_logic_vector(7 downto 0);  -- DATA_RDATA <- ram[DATA_ADDR] pokud DATA_EN='1'
   DATA_RDWR  : out std_logic;                    -- cteni (1) / zapis (0)
   DATA_EN    : out std_logic;                    -- povoleni cinnosti

   -- vstupni port
   IN_DATA   : in std_logic_vector(7 downto 0);   -- IN_DATA <- stav klavesnice pokud IN_VLD='1' a IN_REQ='1'
   IN_VLD    : in std_logic;                      -- data platna
   IN_REQ    : out std_logic;                     -- pozadavek na vstup data

   -- vystupni port
   OUT_DATA : out  std_logic_vector(7 downto 0);  -- zapisovana data
   OUT_BUSY : in std_logic;                       -- LCD je zaneprazdnen (1), nelze zapisovat
   OUT_INV  : out std_logic;                      -- pozadavek na aktivaci inverzniho zobrazeni (1)
   OUT_WE   : out std_logic;                      -- LCD <- OUT_DATA pokud OUT_WE='1' a OUT_BUSY='0'

   -- stavove signaly
   READY    : out std_logic;                      -- hodnota 1 znamena, ze byl procesor inicializovan
   DONE     : out std_logic                       -- hodnota 1 znamena, ze procesor ukoncil vykonavani programu (narazil na instrukci halt)    
 );
end cpu;


-- ----------------------------------------------------------------------------
--                      Architecture declaration
-- ----------------------------------------------------------------------------
architecture behavioral of cpu is

    signal pc : std_logic_vector(12 downto 0);
    signal pc_inc : std_logic;
    signal pc_dec : std_logic;

    signal ptr : std_logic_vector(12 downto 0);
    signal ptr_inc : std_logic;
    signal ptr_dec : std_logic;

    signal cnt : std_logic_vector(7 downto 0); 
    signal cnt_inc : std_logic;
    signal cnt_dec : std_logic;

    signal mx1_sel : std_logic;
    signal mx2_sel : std_logic_vector(1 downto 0);

    signal hex_val : std_logic_vector(7 downto 0);

    type fsm_state is (
        sidle,
        sinit,
        sfetch0,
        sfetch1,
        sdecode,

        sptr_inc,
        sptr_inc1,
        sptr_dec,
        sptr_dec1,

        smem_ptr_inc0,
        smem_ptr_inc1,
        smem_ptr_inc2,

        smem_ptr_dec0,
        smem_ptr_dec1,
        smem_ptr_dec2,

        sread0,
        sread1, 
        sread2,   
        
        swrite0,
        swrite1,
        swrite2,

        swhile0,
        swhile1,
        swhile2,
        swhile3,
        swhile4,

        swhile_end,
        swhile_end1,
        swhile_end2,
        swhile_end3,
        swhile_end4,

        sdowhile,
        
        sreturn,

        shex0,
        shex1,

        sother
    );

    signal now_state : fsm_state;
    signal next_state : fsm_state;
   

begin
 -- pri tvorbe kodu reflektujte rady ze cviceni INP, zejmena mejte na pameti, ze
 --   - nelze z vice procesu ovladat stejny signal,
 --   - je vhodne mit jeden proces pro popis jedne hardwarove komponenty, protoze pak
 --      - u synchronnich komponent obsahuje sensitivity list pouze CLK a RESET a
 --      - u kombinacnich komponent obsahuje sensitivity list vsechny ctene signaly.
    

    pc_reg: process (CLK, RESET, pc_inc, pc_dec)
    begin
        if RESET = '1' then
            pc <= (others => '0');
        elsif rising_edge(CLK) then
            if pc_inc = '1' then
                if pc = "1111111111111" then    --handling overflow
                    pc <= (others => '0');
                else
                    pc <= pc + 1;
                end if ;   
            end if ;
            if pc_dec = '1' then
                if pc = "0000000000000" then
                    pc <= (others => '1');      --handling overflow
                else
                    pc <= pc - 1;
                end if ;
            end if ;
        end if ;
    end process;

    ptr_reg: process (CLK, RESET, ptr_inc, ptr_dec)
    begin
         if RESET = '1' then
            ptr <= (others => '0');
        elsif rising_edge(CLK) then
            if ptr_inc = '1' then
                if ptr = "1111111111111" then
                    ptr <= (others => '0');     --handling overflow
                else
                    ptr <= ptr + 1;
                end if ;   
            end if ;
            if ptr_dec = '1' then
                if ptr = "0000000000000" then
                    ptr <= (others => '1');     --handling overflow
                else
                    ptr <= ptr - 1;
                end if ;
            end if ;
        end if ;
    end process;

    cnt_reg: process (CLK, RESET, cnt_inc, cnt_dec)
    begin
        if RESET = '1' then
            cnt <= (others => '0');
        elsif rising_edge(CLK) then
            if cnt_inc = '1' then
                cnt <= cnt + 1;
            elsif cnt_dec = '1' then
                cnt <= cnt - 1;
            end if ;
        end if;
    end process;

    mx1: process (pc, ptr, mx1_sel)
    begin
        case( mx1_sel ) is
            when '0' => DATA_ADDR <= ptr;
            when '1' => DATA_ADDR <= pc;
            when others =>        
        end case ;
    end process;

    mx2: process (mx2_sel, IN_DATA, DATA_RDATA)
    begin
        case( mx2_sel ) is
        
            when "00" => DATA_WDATA <= IN_DATA;
            when "01" => DATA_WDATA <= hex_val;     --decode
            when "10" => DATA_WDATA <= DATA_RDATA - 1;  --inc
            when "11" => DATA_WDATA <= DATA_RDATA + 1;  --dec
            when others =>
        end case ;
    end process;

    hex: process (DATA_RDATA)
    variable tmp : std_logic_vector(7 downto 0);
    begin
        --decoding 0-9
        if DATA_RDATA >= X"30" AND DATA_RDATA <= X"39" then
            tmp := DATA_RDATA - X"30";  --from V -> 0x0V
            hex_val <= tmp(3 downto 0) & "0000";    --shifting from 0x0V -> 0xV0
        elsif DATA_RDATA >= X"41" AND DATA_RDATA <= X"46" then  --decoding A-F
            tmp := DATA_RDATA - X"37";  --from V -> 0x0V
            hex_val <= tmp(3 downto 0) & "0000";    --shifting from 0x0V -> 0xV0
        else
            hex_val <= "00000000";  --if DATA_RDATA contains something different
        end if ;
    end process;


    fsm_now_state: process(RESET, CLK, EN)
    begin
        if RESET = '1' then
            now_state <= sidle;
        elsif rising_edge(CLK) and EN = '1' then
            now_state <= next_state;
        end if ;
    end process;

    fsm_next_state: process(now_state, OUT_BUSY, IN_VLD, DATA_RDATA)
    begin
        ptr_inc <= '0';
        ptr_dec <= '0';
        pc_inc <= '0';
        pc_dec <= '0';
        cnt_inc <= '0';
        cnt_dec <= '0';
        mx1_sel <= '0';
        mx2_sel <= "00";

        DATA_RDWR <= '1';
        DATA_EN <= '0';
        IN_REQ <= '0';
        OUT_WE <= '0';
        OUT_INV <= '0';

        

        case( now_state ) is
        
            when sidle =>
                DONE <= '0';
                READY <= '0';
                next_state <= sinit;

            when sinit =>
                if DATA_RDATA = X"40" then  --we found '@', setting ready to 1
                    READY <= '1';           
                    next_state <= sfetch0;  
                else
                    DATA_EN <= '1';
                    DATA_RDWR <= '1';
                    ptr_inc <= '1';         --initializing ptr to default value in the next state
                    mx1_sel <= '0';
                    next_state <= sinit;
                end if ;
                
            when sfetch0 =>
                DATA_EN <= '1';
                DATA_RDWR <= '1';   --read
                mx1_sel <= '1';     --pc
                next_state <= sfetch1;

            when sfetch1 =>
                --DELAY
                next_state <= sdecode;

            when sdecode =>
                case( DATA_RDATA ) is
                
                    when X"3E" => next_state <= sptr_inc;
                    when X"3C" => next_state <= sptr_dec;
                    when X"2B" => next_state <= smem_ptr_inc0;
                    when X"2D" => next_state <= smem_ptr_dec0;
                    when X"5B" => next_state <= swhile0;
                    when X"5D" => next_state <= swhile_end;
                    when X"28" => next_state <= sdowhile;
                    when X"29" => next_state <= swhile_end;
                    when X"2E" => next_state <= swrite0;
                    when X"2C" => next_state <= sread0;
                    when X"40" => next_state <= sreturn;

                    when X"30" | X"31" | X"32" | X"33" | X"34" | X"35" | X"36" | X"37" | X"38" | X"39" |
                         X"41" | X"42" | X"43" | X"44" | X"45" | X"46" =>
                         next_state <= shex0; 
                        
                    when others => next_state <= sother;
                
                end case ;

            when sptr_inc =>
                mx1_sel <= '0';
                ptr_inc <= '1';
                DATA_RDWR <= '1';   --read
                DATA_EN <= '1';
                next_state <= sptr_inc1;
            
            when sptr_inc1 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

             when sptr_dec =>
                mx1_sel <= '0';
                ptr_dec <= '1';
                DATA_RDWR <= '1';   --read
                DATA_EN <= '1';
                next_state <= sptr_dec1;
            
            when sptr_dec1 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

            when smem_ptr_inc0 =>
                DATA_RDWR <= '1';
                DATA_EN <= '1';
                mx1_sel <= '0';
                next_state <= smem_ptr_inc1;
            
            when smem_ptr_inc1 =>
                DATA_RDWR <= '0';
                mx2_sel <= "11";    --DATA_RDATA + 1
                DATA_EN <= '1';
                next_state <= smem_ptr_inc2;

            when smem_ptr_inc2 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

            when smem_ptr_dec0 =>
                DATA_RDWR <= '1';
                DATA_EN <= '1';
                mx1_sel <= '0';
                next_state <= smem_ptr_dec1;
            
            when smem_ptr_dec1 =>
                DATA_RDWR <= '0';
                mx2_sel <= "10";    --DATA_RDATA - 1
                DATA_EN <= '1';
                next_state <= smem_ptr_dec2;

            when smem_ptr_dec2 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

            when swrite0 =>
                DATA_EN <= '1';
                DATA_RDWR <= '1';
                mx1_sel <= '0';
                next_state <= swrite1;

            when swrite1 =>
                DATA_EN <= '1';
                DATA_RDWR <= '1';
                mx1_sel <= '0';
                if OUT_BUSY = '0' then
                    OUT_WE <= '1';
                    OUT_INV <= '0';
                    OUT_DATA <= DATA_RDATA;
                    next_state <= swrite2;
                else
                    next_state <= swrite1;
                end if ;

            when swrite2 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

            when sread0 =>
                DATA_EN <= '1';
                DATA_RDWR <= '0';
                mx1_sel <= '0';
                next_state <= sread1;

            when sread1 =>
                IN_REQ <= '1';
                if IN_VLD = '1' then
                    DATA_EN <= '1';
                    DATA_RDWR <= '0';
                    mx2_sel <= "00";
                    next_state <= sread2;
                else
                    next_state <= sread1;
                end if ;

            when sread2 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

            when sreturn =>
                pc_inc <= '0';
                pc_dec <= '0';
                DONE <= '1';

            when sother =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;
                
            when swhile0 =>
                DATA_EN <= '1';
                mx1_sel <= '0';
                pc_inc <= '1';
                DATA_RDWR <= '1';
                next_state <= swhile1;

            when swhile1 =>
                if DATA_RDATA = X"00" then
                    cnt_inc <= '1';
                    next_state <= swhile2;
                else
                    next_state <= sfetch0;
                end if ;

            when swhile2 =>
                mx1_sel <= '1';
                DATA_RDWR <= '1';
                DATA_EN <= '1';
                next_state <= swhile3;
            
            when swhile3 =>
                mx1_sel <= '1';
                if DATA_RDATA = X"5B" OR DATA_RDATA = X"28" then  --[ || (
                    cnt_inc <= '1';
                elsif DATA_RDATA = X"5D" OR DATA_RDATA = X"29" then   --] || )
                    cnt_dec <= '1';
                end if ;
                pc_inc <= '1';
                next_state <= swhile4;

            when swhile4 =>
                if cnt = "00000000" then
                    next_state <= sfetch0;
                else 
                    next_state <= swhile2; 
                end if ;

            when swhile_end =>
                DATA_EN <= '1';
                DATA_RDWR <= '1';
                mx1_sel <= '0';
                next_state <= swhile_end1;

            when swhile_end1 =>
                if DATA_RDATA = X"00" then
                    mx1_sel <= '1';
                    pc_inc <= '1';
                    next_state <= sfetch0;
                else
                    mx1_sel <= '1';
                    cnt_inc <= '1';
                    pc_dec <= '1';
                    next_state <= swhile_end2;
                end if ;


            when swhile_end2 =>
                mx1_sel <= '1';
                DATA_RDWR <= '1';
                DATA_EN <= '1';
                next_state <= swhile_end3;

            when swhile_end3 =>
                mx1_sel <= '1';
                if DATA_RDATA = X"5D" OR DATA_RDATA = X"29" then  --] || )
                    cnt_inc <= '1';
                elsif DATA_RDATA = X"5B" OR DATA_RDATA = X"28" then   --[ || (
                    cnt_dec <= '1';                    
                end if ;
                pc_dec <= '1';
                next_state <= swhile_end4;

            when swhile_end4 =>
                if cnt = "00000000" then
                    mx1_sel <= '1';
                    pc_inc <= '1';
                    next_state <= sfetch0;
                else
                    next_state <= swhile_end2;
                end if ;

            when sdowhile =>
                pc_inc <= '1';
                next_state <= sfetch0;

            when shex0 =>
                DATA_EN <= '1';
                DATA_RDWR <= '0';
                mx1_sel <= '0';
                mx2_sel <= "01";
                next_state <= shex1;

            when shex1 =>
                mx1_sel <= '1';
                pc_inc <= '1';
                next_state <= sfetch0;

        
            when others =>
        
        end case ;


    end process;

end behavioral;
