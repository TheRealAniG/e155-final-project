// Shared color IDs for uploaded tiles; terrain bits never select the color.
// Entries 0..7 match the integration handoff; unused IDs are magenta.
module map_palette_v1 #(
    parameter PALETTE_FILE = "../../assets/maps/palette_v1.mem"
) (
    input logic [5:0] color_id,
    output wire [23:0] rgb
);
    logic [23:0] colors [0:63];
    initial $readmemh(PALETTE_FILE, colors);
    assign rgb = colors[color_id];
endmodule
