// Six-byte A6 header agreed with Ani: A6 CMD SEQ_H SEQ_L LEN_H LEN_L.
// Total A6 length = 8+payload; A5 and the versioned A7 reply are unchanged.
// A5 publishes complete legacy poses. A6 publishes validated commands and
// a synchronous payload read port for the future command controller.
// A7 snapshots the backend status at CS assertion and returns 32 bytes after
// its command byte. Snapshot CRC takes 30 clk cycles, less than one SPI byte.
// Command consumers must drain payload before the next A6 payload arrives;
// stop-and-wait map commands allow this. A5/A7 do not overwrite the buffer.
module spi_game_receiver (
    input logic clk, reset_n, spi_sck, spi_mosi, spi_cs_n,
    output wire spi_miso,
    output logic pose_valid, packet_error,
    output logic signed [10:0] pose_x, pose_y,
    output logic signed [9:0] pose_cos, pose_sin,
    output logic command_valid,
    output logic [7:0] command_code,
    output logic [15:0] command_seq, command_length,
    output wire [15:0] command_crc,
    input logic [7:0] payload_address,
    output logic [7:0] payload_data,
    // Backend reject/complete are one-cycle pulses after command processing.
    // Only the backend advances map ACK/offset; validation alone never ACKs.
    input logic command_reject,
    input logic command_complete,
    input logic [7:0] command_error,
    input logic [7:0] map_state, last_map_cmd, map_error, map_id,
    input logic [15:0] last_map_seq, next_offset, received_count, map_crc
);
    logic transaction_start, transaction_end, partial_byte, byte_valid;
    logic [7:0] rx_byte, tx_byte, byte_count, packet_type;
    logic overflow;
    logic [79:0] pose_packet;
    logic [7:0] pose_xor, last_error, data_count, checkpoint_count;
    logic [15:0] rx_crc, next_rx_crc, received_crc;
    (* syn_ramstyle = "block_ram" *) logic [7:0] payload [0:255];
    logic [239:0] status_snapshot;
    logic [15:0] status_crc, next_status_crc;
    logic [4:0] status_crc_index;
    logic status_crc_busy;
    wire signed [15:0] x_word = pose_packet[71:56];
    wire signed [15:0] y_word = pose_packet[55:40];
    wire signed [15:0] c_word = pose_packet[39:24];
    wire signed [15:0] s_word = pose_packet[23:8];
    wire pose_fits = x_word >= -16'sd1024 && x_word <= 16'sd1023 &&
                     y_word >= -16'sd1024 && y_word <= 16'sd1023 &&
                     c_word >= -16'sd256 && c_word <= 16'sd256 &&
                     s_word >= -16'sd256 && s_word <= 16'sd256;
    // Keep the A5 publication enable independent of the A6 length/CRC/error
    // mux. A shared frame_error gate formerly put map-header arithmetic on
    // the critical path to every pose register's clock enable.
    wire pose_frame_ok = !partial_byte && !overflow && byte_count == 10 &&
                         pose_xor == 0 && pose_fits;
    wire known_command = command_code == 8'h10 || command_code == 8'h11 ||
                         command_code == 8'h12 || command_code == 8'h13 || command_code == 8'h20;
    logic [7:0] frame_error;
    assign command_crc = received_crc;

    spi_byte_slave i_BYTES (.*);
    crc16_byte i_RX_CRC (.crc(rx_crc), .data(rx_byte), .next_crc(next_rx_crc));
    crc16_byte i_STATUS_CRC (.crc(status_crc),
        .data(status_snapshot[239 - status_crc_index*8 -: 8]), .next_crc(next_status_crc));

    // Read and write are clocked so this staging buffer can infer EBR.
    always_ff @(posedge clk) begin
        payload_data <= payload[payload_address];
        if (reset_n && byte_valid && packet_type == 8'ha6 && command_length <= 131 &&
            byte_count >= 6 && {8'b0, byte_count} < command_length + 16'd6)
            payload[byte_count - 8'd6] <= rx_byte;
    end

    always_comb begin
        tx_byte = 0;
        if (packet_type == 8'ha7) begin
            if (byte_count >= 1 && byte_count <= 30)
                tx_byte = status_snapshot[239 - (byte_count-1)*8 -: 8];
            else if (byte_count == 31) tx_byte = status_crc[15:8];
            else if (byte_count == 32) tx_byte = status_crc[7:0];
        end
        frame_error = 0;
        if (partial_byte) frame_error = 10;
        else case (packet_type)
            8'ha5: begin
                if (overflow || byte_count != 10) frame_error = byte_count < 10 ? 10 : 6;
                else if (pose_xor != 0 || !pose_fits) frame_error = 8;
            end
            8'ha6: begin
                if (byte_count < 6) frame_error = 10;
                else if (command_length > 131) frame_error = 6;
                else if (overflow ||
                    {8'b0, byte_count} != command_length + 16'd8)
                    frame_error = {8'b0, byte_count} < command_length + 16'd8 ? 10 : 6;
                else if (received_crc != rx_crc) frame_error = 1;
                else if (!known_command) frame_error = 3;
                else case (command_code)
                    8'h10: if (command_length < 26 || command_length > 90 ||
                                  checkpoint_count > 8 ||
                                  command_length != 16'd26 + {5'b0, checkpoint_count, 3'b0}) frame_error = 6;
                    8'h11: if (data_count == 0 || data_count > 128 ||
                                  command_length != {8'b0, data_count} + 16'd3) frame_error = 6;
                    8'h12, 8'h13: if (command_length != 0) frame_error = 6;
                    8'h20: if (command_length != 48) frame_error = 6;
                    default: frame_error = 3;
                endcase
            end
            8'ha7: if (overflow || byte_count != 33) frame_error = byte_count < 33 ? 10 : 6;
            default: if (byte_count != 0) frame_error = 3;
        endcase
    end

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            byte_count <= 0; packet_type <= 0; overflow <= 0;
            pose_packet <= 0; pose_xor <= 0; rx_crc <= 16'hffff; received_crc <= 0;
            data_count <= 0; checkpoint_count <= 0;
            command_code <= 0; command_seq <= 0; command_length <= 0;
            command_valid <= 0; pose_valid <= 0; packet_error <= 0; last_error <= 0;
            pose_x <= 96; pose_y <= 96; pose_cos <= 256; pose_sin <= 0;
            status_snapshot <= 0; status_crc <= 16'hffff;
            status_crc_index <= 0; status_crc_busy <= 0;
        end else begin
            pose_valid <= 0; command_valid <= 0; packet_error <= 0;
            if (command_complete) last_error <= 0;
            if (command_reject) last_error <= command_error;
            if (status_crc_busy) begin
                status_crc <= next_status_crc;
                if (status_crc_index == 29) status_crc_busy <= 0;
                else status_crc_index <= status_crc_index + 1'b1;
            end
            if (transaction_start) begin
                byte_count <= 0; packet_type <= 0; overflow <= 0;
                pose_packet <= 0; pose_xor <= 0; rx_crc <= 16'hffff; received_crc <= 0;
                command_code <= 0; command_seq <= 0; command_length <= 0;
                data_count <= 0; checkpoint_count <= 0;
                status_snapshot <= {8'h5a, 8'h01, map_state, last_map_cmd, last_map_seq,
                    next_offset, (map_error != 0 ? map_error : last_error), map_id,
                    received_count, map_crc, 128'b0};
                status_crc <= 16'hffff; status_crc_index <= 0; status_crc_busy <= 1;
            end else if (transaction_end) begin
                if (frame_error != 0) begin
                    packet_error <= 1; last_error <= frame_error;
                end
                if (packet_type == 8'ha5) begin
                    if (pose_frame_ok) begin
                        pose_x <= x_word[10:0]; pose_y <= y_word[10:0];
                        pose_cos <= c_word[9:0]; pose_sin <= s_word[9:0];
                        pose_valid <= 1;
                    end
                end else if (packet_type == 8'ha6 && frame_error == 0) begin
                    command_valid <= 1;
                    last_error <= 0;
                end
            end else if (byte_valid) begin
                if (byte_count < 139) byte_count <= byte_count + 1'b1;
                else overflow <= 1;
                if (byte_count == 0) begin
                    packet_type <= rx_byte;
                    rx_crc <= next_rx_crc;
                end
                if (byte_count < 10) begin
                    pose_packet <= {pose_packet[71:0], rx_byte};
                    pose_xor <= pose_xor ^ rx_byte;
                end
                if (packet_type == 8'ha6) begin
                    case (byte_count)
                        1: command_code <= rx_byte;
                        2: command_seq[15:8] <= rx_byte;
                        3: command_seq[7:0] <= rx_byte;
                        4: command_length[15:8] <= rx_byte;
                        5: command_length[7:0] <= rx_byte;
                        default: ;
                    endcase
                    if (byte_count == 8) data_count <= rx_byte;
                    if (byte_count == 11) checkpoint_count <= rx_byte;
                    if (byte_count <= 5 || {8'b0, byte_count} < command_length + 16'd6)
                        rx_crc <= next_rx_crc;
                    else if ({8'b0, byte_count} == command_length + 16'd6)
                        received_crc[15:8] <= rx_byte;
                    else if ({8'b0, byte_count} == command_length + 16'd7)
                        received_crc[7:0] <= rx_byte;
                end
            end
        end
    end
endmodule
