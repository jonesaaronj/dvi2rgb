library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

package hdmi_edid_pkg is

    type edid_rom_t is array (0 to 255) of std_logic_vector(7 downto 0);

    -- Helper: Convert an ASCII character to an 8-bit std_logic_vector
    function char_to_slv(c : character) return std_logic_vector;

    -- Main builder function: constructs the full 256-byte EDID + valid checksums
    function build_hdmi_edid(
        monitor_name : string(1 to 9) := "FPGA-HDMI"
    ) return edid_rom_t;

end package hdmi_edid_pkg;

package body hdmi_edid_pkg is

    function char_to_slv(c : character) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(character'pos(c), 8));
    end function;

    function build_hdmi_edid(
        monitor_name : string(1 to 9) := "FPGA-HDMI"
    ) return edid_rom_t is
        variable rom : edid_rom_t := (others => x"00");
        variable sum : unsigned(7 downto 0);
    begin
        -----------------------------------------------------------------------
        -- BLOCK 0: Base VESA EDID 1.3 (Bytes 0 to 127)
        -----------------------------------------------------------------------
        -- 1. Fixed 8-byte EDID Header
        rom(0) := x"00"; rom(1) := x"FF"; rom(2) := x"FF"; rom(3) := x"FF";
        rom(4) := x"FF"; rom(5) := x"FF"; rom(6) := x"FF"; rom(7) := x"00";

        -- 2. Manufacturer ID ("DEL" = 0x10AC), Product Code, Serial, Week/Year
        rom(8)  := x"10"; rom(9)  := x"AC"; -- Manufacturer: "DEL"
        rom(10) := x"10"; rom(11) := x"00"; -- Product ID
        rom(12) := x"01"; rom(13) := x"00"; rom(14) := x"00"; rom(15) := x"00"; -- Serial #1
        rom(16) := x"01";                   -- Week 1
        rom(17) := std_logic_vector(to_unsigned(2026 - 1990, 8)); -- Year: 2026
        rom(18) := x"01"; rom(19) := x"03"; -- EDID Version 1.3

        -- 3. Basic Display Parameters (Digital Input, 53x30 cm, Gamma 2.2)
        rom(20) := x"80"; -- Digital video input
        rom(21) := std_logic_vector(to_unsigned(53, 8)); -- Max H size (cm)
        rom(22) := std_logic_vector(to_unsigned(30, 8)); -- Max V size (cm)
        rom(23) := x"78"; -- Gamma 2.20 ((2.20 * 100) - 100 = 120 = 0x78)
        rom(24) := x"EA"; -- RGB color, preferred timing in DTD1

        -- 4. Chromaticity Coordinates (Standard sRGB)
        rom(25) := x"EE"; rom(26) := x"95"; rom(27) := x"A3"; rom(28) := x"54";
        rom(29) := x"4C"; rom(30) := x"99"; rom(31) := x"26"; rom(32) := x"0F";
        rom(33) := x"50"; rom(34) := x"54";

        -- 5. Established & Standard Timings
        rom(35) := x"A1"; rom(36) := x"08"; rom(37) := x"00";
        rom(38) := x"81"; rom(39) := x"80"; -- 1280x1024 @ 60Hz
        rom(40) := x"81"; rom(41) := x"40"; -- 1280x960  @ 60Hz
        rom(42) := x"95"; rom(43) := x"00"; -- 1440x900  @ 60Hz
        rom(44) := x"B3"; rom(45) := x"00"; -- 1680x1050 @ 60Hz
        rom(46) := x"01"; rom(47) := x"01"; rom(48) := x"01"; rom(49) := x"01";
        rom(50) := x"01"; rom(51) := x"01"; rom(52) := x"01"; rom(53) := x"01";

        -- 6. Detailed Timing Descriptor 1: 1920x1080 @ 60Hz (148.50 MHz Pixel Clock)
        rom(54) := x"02"; rom(55) := x"3A"; -- Pixel clock: 14850 * 10 kHz = 148.5 MHz
        rom(56) := x"80"; -- H Active LSB (1920 = 0x780)
        rom(57) := x"18"; -- H Blanking LSB (280 = 0x118)
        rom(58) := x"71"; -- H Active/Blanking MSB
        rom(59) := x"38"; -- V Active LSB (1080 = 0x438)
        rom(60) := x"2D"; -- V Blanking LSB (45 = 0x02D)
        rom(61) := x"40"; -- V Active/Blanking MSB
        rom(62) := x"58"; -- H Sync Offset (88 px)
        rom(63) := x"2C"; -- H Sync Pulse Width (44 px)
        rom(64) := x"45"; -- V Sync Offset (4 lines) & Width (5 lines)
        rom(65) := x"00"; -- Sync MSBs
        rom(66) := x"13"; rom(67) := x"2B"; rom(68) := x"21"; -- Image size (mm)
        rom(69) := x"00"; rom(70) := x"00"; -- No border
        rom(71) := x"1E"; -- Non-interlaced, Digital Separate (+HSync, +VSync)

        -- 7. Monitor Name Descriptor (Human-readable string!)
        rom(72) := x"00"; rom(73) := x"00"; rom(74) := x"00";
        rom(75) := x"FC"; -- Tag 0xFC = Monitor Name
        rom(76) := x"00";
        for i in 1 to 9 loop
            rom(76 + i) := char_to_slv(monitor_name(i));
        end loop;
        rom(86) := x"0A"; -- Newline terminator
        rom(87) := x"20"; rom(88) := x"20"; rom(89) := x"20";

        -- 8. Monitor Range Limits Descriptor (50-75 Hz V, 30-83 kHz H, 170 MHz max)
        rom(90) := x"00"; rom(91) := x"00"; rom(92) := x"00";
        rom(93) := x"FD"; rom(94) := x"00";
        rom(95) := std_logic_vector(to_unsigned(50, 8));  -- Min V rate: 50 Hz
        rom(96) := std_logic_vector(to_unsigned(75, 8));  -- Max V rate: 75 Hz
        rom(97) := std_logic_vector(to_unsigned(30, 8));  -- Min H rate: 30 kHz
        rom(98) := std_logic_vector(to_unsigned(83, 8));  -- Max H rate: 83 kHz
        rom(99) := std_logic_vector(to_unsigned(17, 8));  -- Max pixel clock: 170 MHz
        rom(100) := x"00";
        rom(101) := x"0A";
        rom(102 to 107) := (others => x"20");

        -- 9. Serial Number Descriptor ("00000001")
        rom(108) := x"00"; rom(109) := x"00"; rom(110) := x"00";
        rom(111) := x"FF"; rom(112) := x"00";
        rom(113 to 119) := (others => char_to_slv('0'));
        rom(120) := char_to_slv('1');
        rom(121) := x"0A";
        rom(122 to 125) := (others => x"20");

        -- 10. Extension Flag & Automatic Block 0 Checksum
        rom(126) := x"01"; -- 1 CEA-861 Extension Block follows
        sum := (others => '0');
        for i in 0 to 126 loop
            sum := sum + unsigned(rom(i));
        end loop;
        rom(127) := std_logic_vector(to_unsigned(0, 8) - sum);

        -----------------------------------------------------------------------
        -- BLOCK 1: CEA-861 Extension Block (HDMI + Audio, Bytes 128 to 255)
        -----------------------------------------------------------------------
        rom(128) := x"02"; -- CEA Extension Tag
        rom(129) := x"03"; -- Revision 3
        rom(130) := x"28"; -- 25 bytes (4-byte header + 21 bytes of data blocks)
        rom(131) := x"60"; -- Underscan (bit 6) + Basic Audio (bit 5) + 0 DTD (bit 0)

        -- Video Data Block (Tag 2, Length 6)
        rom(132) := x"46"; -- Header: Video Data Block (6 bytes)
        rom(133) := x"90"; -- VIC 16 (1920x1080p @ 60Hz, Native)
        rom(134) := x"04"; -- VIC 4  (1280x720p  @ 60Hz)
        rom(135) := x"1F"; -- VIC 31 (1920x1080p @ 50Hz)
        rom(136) := x"13"; -- VIC 19 (1280x720p  @ 50Hz)
        rom(137) := x"03"; -- VIC 3  (720x480p   @ 60Hz, 16:9)
        rom(138) := x"12"; -- VIC 18 (720x576p   @ 50Hz, 16:9)

        -- 2. Audio Data Block (Tag 1, Length 18 = 6 SADs -> Bytes 139..157)
        rom(139) := x"32"; -- Header: Tag 1 (001_00000) | Length 18 (10010) = 0x32

        -- SAD 1: 6-Channel (5.1) L-PCM (32/44.1/48/88.2/96/176.4/192 kHz, 16/20/24-bit)
        rom(140) := x"0D"; -- Format 1 (L-PCM), 6 Channels (5 + 1 = 6)
        rom(141) := x"7F"; -- All sample rates up to 192 kHz
        rom(142) := x"07"; -- 24-bit | 20-bit | 16-bit

        -- SAD 2: Dolby Digital / AC-3 (6-ch, 32/44.1/48 kHz, 640 kbps)
        rom(143) := x"15"; -- Format 2 (AC-3), 6 Channels
        rom(144) := x"07"; -- 48 / 44.1 / 32 kHz
        rom(145) := x"50"; -- Max bitrate 640 kbps (80 * 8)

        -- SAD 3: DTS (6-ch, 32/44.1/48 kHz, 1536 kbps)
        rom(146) := x"3D"; -- Format 7 (DTS), 6 Channels
        rom(147) := x"07"; -- 48 / 44.1 / 32 kHz
        rom(148) := x"C0"; -- Max bitrate 1536 kbps (192 * 8)

        -- SAD 4: Dolby Digital Plus + Dolby Atmos (E-AC-3, 8-ch, 32/44.1/48 kHz, Atmos JOC flag)
        rom(149) := x"57"; -- Format 10 (E-AC-3, bits [6:3]=1010), 8 Channels (7 + 1 = 8)
        rom(150) := x"07"; -- 48 / 44.1 / 32 kHz
        rom(151) := x"01"; -- Bit 0 = 1: Supports Dolby Atmos (JOC) over E-AC-3

        -- SAD 5: DTS-HD / DTS-HD Master Audio (8-ch, up to 192 kHz)
        rom(152) := x"5F"; -- Format 11 (DTS-HD, bits [6:3]=1011), 8 Channels
        rom(153) := x"7F"; -- All sample rates up to 192 kHz
        rom(154) := x"01"; -- DTS-HD profile/extension byte

        -- SAD 6: Dolby TrueHD + Dolby Atmos (MAT, 8-ch, up to 192 kHz)
        rom(155) := x"67"; -- Format 12 (MLP/TrueHD, bits [6:3]=1100), 8 Channels
        rom(156) := x"7F"; -- All sample rates up to 192 kHz
        rom(157) := x"01"; -- Bit 0 = 1: Supports Dolby Atmos over TrueHD

        -- 3. Speaker Allocation Data Block (Tag 4, Length 3 -> Bytes 158..161)
        rom(158) := x"83"; -- Header: Speaker Allocation (3 bytes)
        rom(159) := x"0F"; -- 5.1 layout: FL/FR (bit 0) + LFE (bit 1) + FC (bit 2) + RL/RR (bit 3)
        rom(160) := x"00";
        rom(161) := x"00";

        -- 4. HDMI Vendor-Specific Data Block (Tag 3, Length 5 -> Bytes 162..167)
        rom(162) := x"65"; -- Header: VSDB (5 bytes)
        rom(163) := x"03"; rom(164) := x"0C"; rom(165) := x"00"; -- HDMI Licensing OUI
        rom(166) := x"10"; rom(167) := x"00"; -- Physical Address 1.0.0.0

        -- Automatic Block 1 Checksum
        sum := (others => '0');
        for i in 128 to 254 loop
            sum := sum + unsigned(rom(i));
        end loop;
        rom(255) := std_logic_vector(to_unsigned(0, 8) - sum);

        return rom;
    end function;

end package body hdmi_edid_pkg;
