// SPI v1 active-map storage: 80x60 byte tiles. No reset or initialization of
// the array: readiness, not RAM contents, determines whether a map is valid.
// One synchronous read and one write port; suitable for iCE40 EBR inference.
module map_tile_ram (
    input logic clk, write_enable,
    input logic [12:0] write_address, read_address,
    input logic [7:0] write_data,
    output logic [7:0] read_data
);
    (* syn_ramstyle = "block_ram" *) logic [7:0] tiles [0:4799];
    always_ff @(posedge clk) begin
        if (write_enable && write_address < 4800) tiles[write_address] <= write_data;
        read_data <= tiles[read_address < 4800 ? read_address : 13'd0];
    end
endmodule
