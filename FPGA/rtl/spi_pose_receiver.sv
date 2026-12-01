// Legacy interface retained for existing tests/users. The shared v1 transport
// now handles byte reception; this wrapper exposes only the A5 pose outputs.
module spi_pose_receiver (
    input logic clk, reset_n, spi_sck, spi_mosi, spi_cs_n,
    output logic pose_valid, packet_error,
    output logic signed [10:0] pose_x, pose_y,
    output logic signed [9:0] pose_cos, pose_sin
);
    wire unused_miso;
    wire command_valid;
    wire [7:0] command_code, payload_data;
    wire [15:0] command_seq, command_length;
    spi_game_receiver i_PROTOCOL (
        .clk(clk), .reset_n(reset_n), .spi_sck(spi_sck), .spi_mosi(spi_mosi), .spi_cs_n(spi_cs_n),
        .spi_miso(unused_miso), .pose_valid(pose_valid), .packet_error(packet_error),
        .pose_x(pose_x), .pose_y(pose_y), .pose_cos(pose_cos), .pose_sin(pose_sin),
        .command_valid(command_valid), .command_code(command_code), .command_seq(command_seq),
        .command_length(command_length), .command_crc(), .payload_address(8'd0), .payload_data(payload_data),
        .command_reject(command_valid), .command_complete(1'b0), .command_error(8'd3),
        .map_state(8'd0), .last_map_cmd(8'd0), .map_error(8'd0), .map_id(8'd0),
        .last_map_seq(16'd0), .next_offset(16'd0), .received_count(16'd0), .map_crc(16'd0)
    );
endmodule
