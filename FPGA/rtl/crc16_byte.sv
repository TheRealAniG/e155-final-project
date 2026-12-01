// CRC-16/CCITT-FALSE: init FFFF, polynomial 1021, MSB first, xorout 0000.
// The caller owns initialization and selects the bytes included in the CRC.
module crc16_byte (
    input logic [15:0] crc,
    input logic [7:0] data,
    output logic [15:0] next_crc
);
    logic [15:0] value;
    always_comb begin
        value = crc ^ {data, 8'h00};
        for (int bit_index = 0; bit_index < 8; bit_index++)
            value = value[15] ? (value << 1) ^ 16'h1021 : value << 1;
        next_crc = value;
    end
endmodule
