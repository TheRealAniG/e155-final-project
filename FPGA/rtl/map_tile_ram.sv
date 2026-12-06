// SPI v1 active-map storage: 80x60 byte tiles. No reset or initialization of
// the array: readiness, not RAM contents, determines whether a map is valid.
// Upload writes while the display is blank. At other times the controller
// selects either the CRC scanner or the renderer as the synchronous reader.
module map_tile_ram (
    input logic clk, write_enable,
    input logic [12:0] write_address, read_address,
    input logic [7:0] write_data,
    output logic [7:0] read_data
);
    wire write_tile = write_enable && write_address < 13'd4800;
    wire [12:0] safe_read_address = read_address < 13'd4800 ? read_address : 13'd0;
    wire [12:0] address = write_tile ? write_address : safe_read_address;
    wire [15:0] word_out;

    // One tile per 16-bit word saves a byte-select mux and fits in one block.
    // Both low nibbles are written. The upper byte is unused.
    SP256K i_TILE_SPRAM (
        .CK(clk), .CS(1'b1), .WE(write_tile), .AD({1'b0, address}),
        .DI({8'd0, write_data}), .MASKWE(4'b0011), .DO(word_out),
        .STDBY(1'b0), .SLEEP(1'b0), .PWROFF_N(1'b1)
    );
    assign read_data = word_out[7:0];
endmodule
