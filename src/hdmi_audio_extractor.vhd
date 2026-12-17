library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity hdmi_audio_extractor is
    Port (
        PixelClk   : in  std_logic;
        Rst        : in  std_logic; -- Active-high reset (not aPixelClkLckd)
        ch0_tmds   : in  std_logic_vector(9 downto 0); -- Blue / Sync / Packet Header lane
        ch1_tmds   : in  std_logic_vector(9 downto 0); -- Green / Subpackets 0..3 lane
        ch2_tmds   : in  std_logic_vector(9 downto 0); -- Red / Subpackets 0..3 lane
        vid_pVDE   : in  std_logic; -- Active video flag (Data Islands only occur when '0')

        -- Output interface for all HDMI Audio Packets
        pkt_valid  : out std_logic; -- 1-cycle pulse when an audio packet is captured
        pkt_type   : out std_logic_vector(7 downto 0);  -- Captured Packet Type (HB0)
        pkt_header : out std_logic_vector(23 downto 0); -- Full 24-bit Header (HB2, HB1, HB0)
        pkt_sub0   : out std_logic_vector(55 downto 0); -- Subpacket 0 (56 data bits, ECC stripped)
        pkt_sub1   : out std_logic_vector(55 downto 0); -- Subpacket 1 (56 data bits)
        pkt_sub2   : out std_logic_vector(55 downto 0); -- Subpacket 2 (56 data bits)
        pkt_sub3   : out std_logic_vector(55 downto 0)  -- Subpacket 3 (56 data bits)
    );
end hdmi_audio_extractor;

architecture Behavioral of hdmi_audio_extractor is

    -- HDMI 1.4+ Data Island Leading & Trailing Guard Band (Ch1 & Ch2)
    -- Reversed for Digilent pDataInBnd(9 downto 0) where bit 0 is first on the wire
    constant DI_GUARD_BAND : std_logic_vector(9 downto 0) := "1100110010";

    -- TERC4 10-bit to 4-bit combinational decoder function (Digilent bit order: bit 0 = first on wire)
    function terc4_decode(sym : std_logic_vector(9 downto 0)) return std_logic_vector is
    begin
        case sym is
            when "0011100101" => return x"0";
            when "1100011001" => return x"1";
            when "0010011101" => return x"2";
            when "0100011101" => return x"3";
            when "1000111010" => return x"4";
            when "0111100010" => return x"5";
            when "0111000110" => return x"6";
            when "0011110010" => return x"7";
            when "0011001101" => return x"8";
            when "1001110010" => return x"9";
            when "0011100110" => return x"A";
            when "0110001101" => return x"B";
            when "0111000101" => return x"C";
            when "1000111001" => return x"D";
            when "1100011010" => return x"E";
            when "1100001101" => return x"F";
            when others       => return x"0";
        end case;
    end function;

    signal d0, d1, d2     : std_logic_vector(3 downto 0);
    signal is_gb          : std_logic;
    signal in_data_island : std_logic := '0';
    signal prev_is_gb     : std_logic := '0';
    signal clk_cnt        : unsigned(4 downto 0) := (others => '0'); -- 0 to 31

begin

    d0 <= terc4_decode(ch0_tmds);
    d1 <= terc4_decode(ch1_tmds);
    d2 <= terc4_decode(ch2_tmds);

    is_gb <= '1' when (vid_pVDE = '0' and ch1_tmds = DI_GUARD_BAND and ch2_tmds = DI_GUARD_BAND) else '0';

    process(PixelClk)
        variable v_hdr_shift  : std_logic_vector(31 downto 0) := (others => '0');
        variable v_sub0_shift : std_logic_vector(63 downto 0) := (others => '0');
        variable v_sub1_shift : std_logic_vector(63 downto 0) := (others => '0');
        variable v_sub2_shift : std_logic_vector(63 downto 0) := (others => '0');
        variable v_sub3_shift : std_logic_vector(63 downto 0) := (others => '0');
    begin
        if rising_edge(PixelClk) then
            if (Rst = '1' or vid_pVDE = '1') then
                in_data_island <= '0';
                prev_is_gb     <= '0';
                clk_cnt        <= (others => '0');
                pkt_valid      <= '0';
                v_hdr_shift    := (others => '0');
                v_sub0_shift   := (others => '0');
                v_sub1_shift   := (others => '0');
                v_sub2_shift   := (others => '0');
                v_sub3_shift   := (others => '0');
            else
                pkt_valid  <= '0';
                prev_is_gb <= is_gb;

                if in_data_island = '0' then
                    -- 2 consecutive Guard Band clocks enter Data Island
                    if (prev_is_gb = '1' and is_gb = '1') then
                        in_data_island <= '1';
                        clk_cnt        <= (others => '0');
                    end if;
                else
                    -- Trailing Guard Band exits Data Island at packet boundary
                    if (clk_cnt = 0 and is_gb = '1') then
                        in_data_island <= '0';
                    else
                        -- Shift in Header (Ch0 bit 2) & Subpackets 0..3 (Ch1 & Ch2) immediately via variables
                        v_hdr_shift  := d0(2) & v_hdr_shift(31 downto 1);
                        v_sub0_shift := d2(0) & d1(0) & v_sub0_shift(63 downto 2);
                        v_sub1_shift := d2(1) & d1(1) & v_sub1_shift(63 downto 2);
                        v_sub2_shift := d2(2) & d1(2) & v_sub2_shift(63 downto 2);
                        v_sub3_shift := d2(3) & d1(3) & v_sub3_shift(63 downto 2);

                        if clk_cnt = 31 then
                            clk_cnt <= (others => '0');

                            -- UPDATED: Check Header Byte 0 (HB0) for all HDMI Audio & Metadata packets
                            case v_hdr_shift(7 downto 0) is
                                when x"01" | -- Audio Clock Regeneration (N / CTS)
                                     x"02" | -- Audio Sample Packet (L-PCM, AC-3, DTS, E-AC-3 / Atmos)
                                     x"07" | -- One Bit Audio Sample Packet (SACD / DSD)
                                     x"08" | -- DST Audio Packet (Compressed SACD / DSD)
                                     x"09" | -- High Bitrate (HBR) Audio Stream Packet (Dolby TrueHD / Atmos, DTS-HD MA)
                                     x"0B" | -- 3D Audio Sample Packet (up to 32-ch L-PCM)
                                     x"0C" | -- One Bit 3D Audio Sample Packet (3D DSD)
                                     x"0E" | -- Multi-Stream Audio Sample Packet (HDMI 2.0+)
                                     x"0F" | -- One Bit Multi-Stream Audio Sample Packet (HDMI 2.0+)
                                     x"0A" | -- Gamut Metadata Packet (sometimes carries audio/video sync metadata)
                                     x"84" | -- Audio InfoFrame (Channel count, Speaker allocation, Coding type)
                                     x"87" => -- NTSC VBI / Extended Audio Metadata (if used by source)
                                    pkt_valid  <= '1';
                                    pkt_type   <= v_hdr_shift(7 downto 0);
                                    pkt_header <= v_hdr_shift(23 downto 0);
                                    pkt_sub0   <= v_sub0_shift(55 downto 0);
                                    pkt_sub1   <= v_sub1_shift(55 downto 0);
                                    pkt_sub2   <= v_sub2_shift(55 downto 0);
                                    pkt_sub3   <= v_sub3_shift(55 downto 0);
                                when others =>
                                    null; -- Ignore Video AVI InfoFrames, Vendor Specific, Null packets, etc.
                            end case;
                        else
                            clk_cnt <= clk_cnt + 1;
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;

end Behavioral;
