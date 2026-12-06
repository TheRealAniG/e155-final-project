//Description: Compose track, finish line, car sprite, and checkpoint arches
module race_scene #(
    parameter BITMAP = "car.mem",
    parameter PALETTE = "car_palette.mem",
    parameter GHOST_PALETTE = "../../assets/ghost_palette.mem",
    parameter MAP_FILE = "../../assets/maps/rectangle.mem",
    parameter bit UPLOAD_SUPPORT = 0,
    parameter UPLOAD_PALETTE = "../../assets/maps/palette_v1.mem"
) (
    input logic clk_pix, visible,
    input logic signed [10:0] sx, sy, car_center_x, car_center_y,
    input logic signed [9:0] cos_q8, sin_q8,
    input logic ghost_visible,
    input logic [9:0] ghost_x, ghost_y,
    input logic signed [9:0] ghost_cos, ghost_sin,
    input logic uploaded_mode, uploaded_blank, reset_n, uploaded_metadata_load,
    input logic [7:0] uploaded_tile,
    input logic [719:0] uploaded_metadata,
    output wire [12:0] uploaded_address,
    output wire uploaded_overlay_ready,
    output logic [23:0] rgb
);
    logic finish_line, light_square, finish_q, light_q;
    logic opaque, arch_opaque;
    logic [23:0] car_rgb, arch_rgb;
    logic [23:0] tile_rgb, background, background_q [1:3];
    logic [23:0] arch_rgb_q [0:3];
    logic [3:0] visible_q, arch_opaque_q;
    logic mode_q;
    wire map_mode = UPLOAD_SUPPORT && uploaded_mode;
    wire map_blank = UPLOAD_SUPPORT && uploaded_blank;
    wire [12:0] tile_row = {7'b0,sy[8:3]};
    wire valid_pixel = sx >= 0 && sx < 640 && sy >= 0 && sy < 480;
    assign uploaded_address = valid_pixel ? (tile_row << 6) + (tile_row << 4) +
        {6'b0,sx[9:3]} : 13'd0;
    wire [23:0] uploaded_rgb, uploaded_arch_rgb;
    wire uploaded_finish, uploaded_light, uploaded_arch;
    if (UPLOAD_SUPPORT) begin : UPLOADED
        map_palette_v1 #(.PALETTE_FILE(UPLOAD_PALETTE)) i_PALETTE (
            .color_id(uploaded_tile[7:2]), .rgb(uploaded_rgb));
        map_overlay_renderer i_OVERLAYS (.clk_pix(clk_pix), .reset_n(reset_n),
            .load_metadata(uploaded_metadata_load), .bounds_ready(uploaded_overlay_ready), .sx(sx), .sy(sy),
            .metadata(uploaded_metadata), .finish_line(uploaded_finish), .light_square(uploaded_light),
            .arch_opaque(uploaded_arch), .arch_rgb(uploaded_arch_rgb));
    end else begin : NO_UPLOAD
        assign uploaded_overlay_ready = 1'b1;
        assign uploaded_rgb = 0;
        assign uploaded_arch_rgb = 0;
        assign uploaded_finish = 0;
        assign uploaded_light = 0;
        assign uploaded_arch = 0;
    end

    function automatic logic inside_rect(input integer x, y, left, top, right, bottom);
        return x >= left && x < right && y >= top && y < bottom;
    endfunction

    // The map read is stage one; preserve the pixel-level finish overlay.
    tile_map_renderer #(.MAP_FILE(MAP_FILE)) i_TILE_MAP (
        .clk_pix(clk_pix), .visible(visible), .sx(sx), .sy(sy), .rgb(tile_rgb)
    );
    assign finish_line = inside_rect(sx, sy, 312, 48, 328, 144);
    assign light_square = sx[3] ^ sy[3]; // eight-pixel checker squares
    //Car sprite
    car_sprite #(
        .BITMAP(BITMAP),
        .PALETTE(PALETTE)
    ) i_CAR_SPRITE (
        .clk_pix(clk_pix),
        .sx(sx),
        .sy(sy),
        .car_center_x(car_center_x),
        .car_center_y(car_center_y),
        .cos_q8(cos_q8),
        .sin_q8(sin_q8),
        .opaque(opaque),
        .rgb(car_rgb)
    );

    logic ghost_pixel;
    logic [23:0] ghost_rgb;
    if (UPLOAD_SUPPORT) begin : GHOST
        car_sprite #(.BITMAP(BITMAP), .PALETTE(GHOST_PALETTE)) sprite (
            .clk_pix(clk_pix), .sx(sx), .sy(sy),
            .car_center_x({1'b0,ghost_x}), .car_center_y({1'b0,ghost_y}),
            .cos_q8(ghost_cos), .sin_q8(ghost_sin),
            .opaque(ghost_pixel), .rgb(ghost_rgb)
        );
    end else begin
        assign ghost_pixel = 0;
        assign ghost_rgb = 0;
    end

    //Checkpoint arches
    checkpoint_arches i_CHECKPOINT_ARCHES (
        .sx(sx),
        .sy(sy),
        .opaque(arch_opaque),
        .rgb(arch_rgb)
    );

    // Match the sprite's four stages using the same input pixel.
    always_comb begin
        if (mode_q) begin
            if (uploaded_finish) background = uploaded_light ? 24'hffffff : 24'h101010;
            else background = uploaded_rgb;
        end else begin
            if (finish_q) background = light_q ? 24'hffffff : 24'h101010;
            else background = tile_rgb;
        end
    end
    always_ff @(posedge clk_pix) begin
        visible_q <= {visible_q[2:0], visible && !map_blank};
        mode_q <= map_mode;
        arch_opaque_q[0] <= arch_opaque;
        arch_opaque_q[1] <= mode_q ? uploaded_arch : arch_opaque_q[0];
        finish_q <= finish_line;
        light_q <= light_square;
        background_q[1] <= background;
        arch_rgb_q[0] <= arch_rgb;
        arch_rgb_q[1] <= mode_q ? uploaded_arch_rgb : arch_rgb_q[0];
        for (int i = 2; i < 4; i++) begin
            arch_rgb_q[i] <= arch_rgb_q[i-1];
            arch_opaque_q[i] <= arch_opaque_q[i-1];
        end
        for (int i = 2; i < 4; i++) background_q[i] <= background_q[i-1];
    end

    //Pixel priority: blanking, overhead arches, car, finish, road, grass
    always_comb begin
        if (!visible_q[3]) rgb = 24'h000000;
        else if (arch_opaque_q[3]) rgb = arch_rgb_q[3];
        else if (opaque) rgb = car_rgb;
        else if (map_mode && ghost_visible && ghost_pixel) rgb = ghost_rgb;
        else rgb = background_q[3];
    end
endmodule
