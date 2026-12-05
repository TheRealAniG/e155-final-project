//Description: VGA top; 12 MHz external reference, working 24 MHz pixel PLL.
// Raw PLL lock is exposed on GPIO6 for scope diagnosis.
module fpga_top #(
    parameter int RGB_BITS = 4,
    parameter BITMAP = "../assets/car.mem",
    parameter PALETTE = "../assets/car_palette.mem",
    parameter GHOST_PALETTE = "../assets/ghost_palette.mem",
    parameter MAP_FILE = "../assets/maps/rectangle.mem",
    parameter UPLOAD_PALETTE = "../assets/maps/palette_v1.mem"
) (
    input  logic reset_n, clk_12m,
    input  logic spi_sck, spi_mosi, spi_cs_n,
    output wire spi_miso,
    output logic [RGB_BITS-1:0] vga_red, vga_green, vga_blue,
    output logic vga_hsync, vga_vsync,
    output wire pll_lock_debug
);
    logic reset_pix_n;
    logic signed [10:0] sx, sy;
    logic visible, hsync, vsync, vblank_tick;
    logic signed [10:0] car_center_x, car_center_y;
    logic signed [9:0] cos_q8, sin_q8;
    logic signed [10:0] demo_x, demo_y;
    logic signed [9:0] demo_cos, demo_sin;
    wire command_valid;
    wire [7:0] command_code, payload_data, payload_address;
    wire [7:0] map_payload_address, time_payload_address;
    wire display_packet = command_code == 8'h20;
    wire menu_packet = command_code == 8'h21;
    wire menu_start = command_valid && menu_packet;
    logic menu_read;
    logic [1:0] pending_menu_slot, menu_slot;
    wire time_reading, time_active, split_visible, split_ahead, hud_opaque;
    wire [41:0] display_pose;
    wire ghost_visible;
    wire [9:0] ghost_x, ghost_y;
    wire signed [9:0] ghost_cos, ghost_sin;
    wire [19:0] lap_digits, delta_digits, record_digits;
    wire record_row;
    wire [3:0] split_gate;
    wire [23:0] hud_rgb;
    assign payload_address = (menu_start || menu_read) ? 8'd0 :
                             time_reading ? time_payload_address : map_payload_address;
    wire [15:0] command_seq, command_length, command_crc;
    wire command_reject, command_complete, uploaded_map_ready;
    wire [7:0] command_error, map_state, last_map_cmd, uploaded_map_id, uploaded_tile;
    wire [15:0] last_map_seq, next_offset, map_crc;
    wire [719:0] uploaded_metadata;
    logic clk_pix;
    wire [12:0] uploaded_address;
    wire uploaded_overlay_ready;
    logic uploaded_mode, uploaded_blank;
    wire [719:0] display_metadata = uploaded_metadata;
    // The selector uses the autonomous circuit even if a race map is resident.
    wire menu_active = menu_slot != 0;
    wire show_uploaded = uploaded_mode && !menu_active;
    wire blank_scene = uploaded_blank && !menu_active;
    wire show_race_state = time_active && show_uploaded && !blank_scene;
    // Backend changes metadata only when blanking a new upload at vblank.
    // Before the first upload, preserve the animated demo. Thereafter,
    // invalid/loading maps stay black; no duplicate metadata bank is needed.
    always_ff @(posedge clk_pix or negedge reset_pix_n) begin
        if (!reset_pix_n) begin
            uploaded_mode <= 0; uploaded_blank <= 0;
        end else if (vblank_tick) begin
            if (map_state == 1 || map_state == 2 || map_state == 3) uploaded_mode <= 1;
            if (uploaded_mode || map_state != 0)
                uploaded_blank <= !(uploaded_map_ready && uploaded_overlay_ready);
        end
    end
    // The payload RAM is synchronous. Capture its one-byte menu payload on
    // the next edge and publish the highlight at a frame boundary.
    always_ff @(posedge clk_pix or negedge reset_pix_n) begin
        if (!reset_pix_n) begin
            menu_read <= 0;
            pending_menu_slot <= 0;
            menu_slot <= 0;
        end else begin
            menu_read <= menu_start;
            if (menu_read && payload_data <= 3) pending_menu_slot <= payload_data[1:0];
            if (vblank_tick) menu_slot <= pending_menu_slot;
        end
    end

    logic [23:0] rgb;
    logic [3:0] hsync_q, vsync_q;
    logic pll_locked;
    assign pll_lock_debug = pll_locked;

    //HSOSC #(.CLKHF_DIV("0b01")) i_HSOSC (
        //.CLKHFPU(1'b1),
        //.CLKHFEN(1'b1),
        //.CLKHF(clk_pix)
    //);

    // Existing pixel_pll IP: 12 MHz in, 24 MHz out, SIMPLE feedback,
    // one output, and Enable Lock Port checked. Leave clock settings intact.
    pixel_pll i_PIXEL_PLL (
        .ref_clk_i(clk_12m),
        .rst_n_i(reset_n),
        .lock_o(pll_locked),
        .outcore_o(),
        .outglobal_o(clk_pix)
    );

    //Reset synchronizer
    reset_sync i_RESET_SYNC (
        .clk(clk_pix),
        .reset_n(reset_n && pll_locked),
        //.reset_n(reset_n),
        .reset_sync_n(reset_pix_n)
    );

    //VGA timing
    vga_timing i_VGA_TIMING (
        .clk_pix(clk_pix),
        .reset_n(reset_pix_n),
        .sx(sx),
        .sy(sy),
        .visible(visible),
        .hsync(hsync),
        .vsync(vsync),
        .vblank_tick(vblank_tick)
    );

    //Autonomous motion until MCU display state is available
    demo_motion i_DEMO_MOTION (
        .clk_pix(clk_pix),
        .reset_n(reset_pix_n),
        .vblank_tick(vblank_tick),
        .car_center_x(demo_x),
        .car_center_y(demo_y)
    );

    //Heading follows the clockwise rectangular demo path
    always_comb begin
        demo_cos = 10'sd256;
        demo_sin = 10'sd0;
        if (demo_x == 544 && demo_y < 384) begin
            demo_cos = 10'sd0;
            demo_sin = 10'sd256;
        end else if (demo_y == 384 && demo_x > 96) begin
            demo_cos = -10'sd256;
            demo_sin = 10'sd0;
        end else if (demo_x == 96 && demo_y > 96) begin
            demo_cos = 10'sd0;
            demo_sin = -10'sd256;
        end
    end

    spi_game_receiver i_SPI_POSE (
        .clk(clk_pix), .reset_n(reset_pix_n),
        .spi_sck(spi_sck), .spi_mosi(spi_mosi), .spi_cs_n(spi_cs_n),
        .packet_error(), .spi_miso(spi_miso),
        .command_valid(command_valid), .command_code(command_code),
        .command_seq(command_seq), .command_length(command_length), .command_crc(command_crc),
        .payload_address(payload_address), .payload_data(payload_data),
        .command_reject(command_reject), .command_complete(command_complete), .command_error(command_error),
        .map_state(map_state), .last_map_cmd(last_map_cmd), .map_error(8'd0), .map_id(uploaded_map_id),
        .last_map_seq(last_map_seq), .next_offset(next_offset), .received_count(next_offset), .map_crc(map_crc)
    );
    // Map RAM read port is shared between CRC verification and raster lookup.
    map_upload_controller i_MAP_UPLOAD (
        .clk(clk_pix), .reset_n(reset_pix_n), .vblank_tick(vblank_tick),
        .command_valid(command_valid && !display_packet && !menu_packet), .command_code(command_code), .command_seq(command_seq),
        .command_length(command_length), .command_crc(command_crc),
        .payload_address(map_payload_address), .payload_data(payload_data),
        .command_reject(command_reject), .command_complete(command_complete), .command_error(command_error),
        .map_state(map_state), .last_map_cmd(last_map_cmd), .map_id(uploaded_map_id),
        .last_map_seq(last_map_seq), .next_offset(next_offset), .map_crc(map_crc),
        .map_ready(uploaded_map_ready), .map_metadata(uploaded_metadata),
        .display_address(uploaded_address), .display_data(uploaded_tile)
    );
    race_time_state i_TIME (
        .clk(clk_pix), .reset_n(reset_pix_n), .map_ready(uploaded_map_ready),
        .map_id(uploaded_map_id), .start(command_valid && display_packet),
        .reading(time_reading), .payload_address(time_payload_address), .payload_data(payload_data),
        .vblank_tick(vblank_tick), .active(time_active), .pose(display_pose),
        .ghost_visible(ghost_visible), .ghost_x(ghost_x), .ghost_y(ghost_y),
        .ghost_cos(ghost_cos), .ghost_sin(ghost_sin),
        .record_row(record_row), .record_digits(record_digits), .lap_digits(lap_digits), .delta_digits(delta_digits), .split_gate(split_gate),
        .split_visible(split_visible), .ahead(split_ahead)
    );
    race_time_hud i_HUD (
        .clk(clk_pix), .menu_slot(menu_slot), .menu_pixel(visible && menu_active),
        .demo_title(visible && !menu_active && !show_uploaded && !blank_scene),
        .enable(visible && show_race_state),
        .sx(sx), .sy(sy), .record_row(record_row), .record_digits(record_digits), .lap_digits(lap_digits), .delta_digits(delta_digits),
        .split_gate(split_gate), .split_visible(split_visible), .ahead(split_ahead),
        .opaque(hud_opaque), .rgb(hud_rgb)
    );
    assign car_center_x = show_uploaded ? display_metadata[666:656] : demo_x;
    assign car_center_y = show_uploaded ? display_metadata[650:640] : demo_y;
    assign cos_q8 = show_uploaded ? display_metadata[633:624] : demo_cos;
    assign sin_q8 = show_uploaded ? display_metadata[617:608] : demo_sin;

    //Track, car, finish line, and checkpoint arches
    race_scene #(
        .BITMAP(BITMAP),
        .PALETTE(PALETTE), .GHOST_PALETTE(GHOST_PALETTE),
        .MAP_FILE(MAP_FILE), .UPLOAD_SUPPORT(1), .UPLOAD_PALETTE(UPLOAD_PALETTE)
    ) i_RACE_SCENE (
        .clk_pix(clk_pix),
        .visible(visible),
        .sx(sx),
        .sy(sy),
        .car_center_x(show_race_state ? display_pose[41:31] : car_center_x),
        .car_center_y(show_race_state ? display_pose[30:20] : car_center_y),
        .ghost_visible(show_race_state && ghost_visible), .ghost_x(ghost_x), .ghost_y(ghost_y),
        .ghost_cos(ghost_cos), .ghost_sin(ghost_sin),
        .cos_q8(show_race_state ? display_pose[19:10] : cos_q8),
        .sin_q8(show_race_state ? display_pose[9:0] : sin_q8),
        .uploaded_mode(show_uploaded), .uploaded_blank(blank_scene),
        .reset_n(reset_pix_n), .uploaded_metadata_load(command_complete && last_map_cmd == 8'h10),
        .uploaded_overlay_ready(uploaded_overlay_ready),
        .uploaded_tile(uploaded_tile), .uploaded_metadata(display_metadata),
        .uploaded_address(uploaded_address),
        .rgb(rgb)
    );

    // Match the scene's four stages before the common output register.
    always_ff @(posedge clk_pix or negedge reset_pix_n) begin
        if (!reset_pix_n) begin
            hsync_q <= '1;
            vsync_q <= '1;
        end else begin
            hsync_q <= {hsync_q[2:0], hsync};
            vsync_q <= {vsync_q[2:0], vsync};
        end
    end

    //VGA output registers.
    // RGB_BITS must be 1..8; select it to match the breakout resistor DAC.
    always_ff @(posedge clk_pix or negedge reset_pix_n) begin
        if (!reset_pix_n) begin
            vga_red <= '0;
            vga_green <= '0;
            vga_blue <= '0;
            vga_hsync <= 1'b1;
            vga_vsync <= 1'b1;
        end else begin
            vga_red <= hud_opaque ? hud_rgb[23 -: RGB_BITS] : rgb[23 -: RGB_BITS];
            vga_green <= hud_opaque ? hud_rgb[15 -: RGB_BITS] : rgb[15 -: RGB_BITS];
            vga_blue <= hud_opaque ? hud_rgb[7 -: RGB_BITS] : rgb[7 -: RGB_BITS];
            vga_hsync <= hsync_q[3];
            vga_vsync <= vsync_q[3];
        end
    end
endmodule
