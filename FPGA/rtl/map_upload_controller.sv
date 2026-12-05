// Approved SPI v1 map backend. A7 state is IDLE=0, RECEIVING=1, READY=2,
// ERROR=3. Tile RAM is committed only after readback CRC and vblank_tick.
// Sequence rule: a fresh BEGIN anchors any sequence (supports MCU reboot).
// Other commands increment the last accepted map sequence modulo 65536.
// Exact replay of the LAST accepted command is idempotent: compare header,
// packet CRC, and every payload byte. Older commands are not replayable.
// Stop-and-wait sender: do not issue another A6 until the map ACK matches.
module map_upload_controller (
    input logic clk, reset_n, vblank_tick, command_valid,
    input logic [7:0] command_code,
    input logic [15:0] command_seq, command_length, command_crc,
    output logic [7:0] payload_address,
    input logic [7:0] payload_data,
    output logic command_reject, command_complete,
    output logic [7:0] command_error,
    output logic [7:0] map_state, last_map_cmd, map_id,
    output logic [15:0] last_map_seq, next_offset, map_crc,
    output wire map_ready,
    // 90-byte MAP_BEGIN layout, byte zero at [719:712]; unused gates zero.
    output logic [719:0] map_metadata,
    // Reserved for the next renderer migration. Meaningful only when READY.
    input logic [12:0] display_address,
    output wire [7:0] display_data
);
    typedef enum logic [3:0] {WAIT_COMMAND, READ_WAIT, READ_CAPTURE,
        SELECT_GATE, CHECK_GATE, VALIDATE_BEGIN, VALIDATE_DATA,
        VERIFY_WAIT, VERIFY_CAPTURE, VERIFY_RESULT, WAIT_COMMIT, WAIT_BEGIN_BLANK} state_t;
    typedef enum logic [2:0] {BEGIN_BYTES, DATA_HEADER, DATA_BYTES, SAVE_REPLAY, CHECK_REPLAY, INSTALL_BEGIN} read_kind_t;
    state_t state;
    read_kind_t read_kind;
    logic [7:0] op_code, read_index, op_count;
    logic [15:0] op_seq, op_length, op_crc, op_offset;
    // Packet RAM remains the candidate bank until BEGIN is acknowledged.
    logic [143:0] candidate_header, active_header;
    logic [31:0] active_gates [0:8];
    logic [2:0] gate_byte;
    logic [3:0] gate_index;
    logic [63:0] candidate_gate;
    wire [63:0] received_gate = {candidate_gate[55:0], payload_data};
    wire [31:0] packed_gate = {received_gate[56], received_gate[55],
        received_gate[41:32], received_gate[25:16], received_gate[9:0]};
    always_comb begin
        map_metadata = 0;
        map_metadata[719:576] = active_header;
        for (integer g = 0; g < 9; g = g + 1) begin
            if (active_header[127:120] == 80 && (g == 0 || g <= active_header[103:96]))
                map_metadata[575-g*64 -: 64] = {
                    7'b0, active_gates[g][31],
                    (active_gates[g][30] ? 8'hff : 8'h01),
                    6'b0, active_gates[g][29:20],
                    6'b0, active_gates[g][19:10],
                    6'b0, active_gates[g][9:0]};
        end
    end
    logic header_valid_q, gate_valid_q;
    logic ack_valid, replay_mismatch;
    logic [15:0] last_length, last_crc;
    (* syn_ramstyle = "block_ram" *) logic [7:0] replay_payload [0:255];
    logic [7:0] replay_data;
    logic [12:0] verify_index, ram_read_address, ram_write_address;
    logic [7:0] ram_read_data;
    logic ram_write;
    logic [15:0] running_crc, verify_crc, crc_input, crc_next;
    logic [7:0] crc_data;
    wire signed [15:0] spawn_x = candidate_header[95:80];
    wire signed [15:0] spawn_y = candidate_header[79:64];
    wire signed [15:0] spawn_cos = candidate_header[63:48];
    wire signed [15:0] spawn_sin = candidate_header[47:32];
    wire header_valid = candidate_header[127:120] == 80 &&
        candidate_header[119:112] == 60 && candidate_header[111:104] == 8 &&
        candidate_header[103:96] <= 8 && candidate_header[31:16] == 4800 &&
        op_length == 16'd26 + {5'b0,candidate_header[103:96],3'b0} &&
        spawn_x >= 0 && spawn_x < 640 && spawn_y >= 0 && spawn_y < 480 &&
        spawn_cos >= -16'sd256 && spawn_cos <= 256 &&
        spawn_sin >= -16'sd256 && spawn_sin <= 256;
    wire gate_valid = (candidate_gate[55:48] == 8'h01 || candidate_gate[55:48] == 8'hff) &&
        candidate_gate[31:16] < candidate_gate[15:0] &&
        ((candidate_gate[63:56] == 0 && candidate_gate[47:32] < 640 && candidate_gate[15:0] <= 480) ||
         (candidate_gate[63:56] == 1 && candidate_gate[47:32] < 480 && candidate_gate[15:0] <= 640));
    assign payload_address = read_index;
    assign map_ready = map_state == 2;
    assign display_data = ram_read_data;
    always_comb begin
        ram_write = reset_n && state == READ_CAPTURE && read_kind == DATA_BYTES;
        ram_write_address = next_offset[12:0] + {5'b0,read_index} - 13'd3;
        ram_read_address = (state == VERIFY_WAIT || state == VERIFY_CAPTURE) ? verify_index : display_address;
        crc_input = ram_write ? running_crc : verify_crc;
        crc_data = ram_write ? payload_data : ram_read_data;
    end
    map_tile_ram i_TILES (.clk(clk), .write_enable(ram_write), .write_address(ram_write_address),
        .write_data(payload_data), .read_address(ram_read_address), .read_data(ram_read_data));
    crc16_byte i_CRC (.crc(crc_input), .data(crc_data), .next_crc(crc_next));
    always_ff @(posedge clk) begin
        replay_data <= replay_payload[read_index];
        if (reset_n && state == READ_CAPTURE && read_kind == SAVE_REPLAY)
            replay_payload[read_index] <= payload_data;
    end

    // Only called after effects finish (and payload replay cache is complete).
    task automatic acknowledge;
        last_map_cmd <= op_code; last_map_seq <= op_seq;
        last_length <= op_length; last_crc <= op_crc; ack_valid <= 1;
        command_error <= 0; command_complete <= 1; state <= WAIT_COMMAND;
    endtask
    task automatic reject(input logic [7:0] code);
        command_error <= code; command_reject <= 1; state <= WAIT_COMMAND;
    endtask

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= WAIT_COMMAND; read_kind <= BEGIN_BYTES; read_index <= 0;
            op_code <= 0; op_seq <= 0; op_length <= 0; op_crc <= 0; op_count <= 0; op_offset <= 0;
            candidate_header <= 0; active_header <= 0; gate_index <= 0; gate_byte <= 0;
            candidate_gate <= 0; header_valid_q <= 0; gate_valid_q <= 0;
            ack_valid <= 0; replay_mismatch <= 0; last_length <= 0; last_crc <= 0;
            map_state <= 0; last_map_cmd <= 0; last_map_seq <= 0; map_id <= 0;
            next_offset <= 0; map_crc <= 0; verify_index <= 0;
            running_crc <= 16'hffff; verify_crc <= 16'hffff;
            command_reject <= 0; command_complete <= 0; command_error <= 0;
        end else begin
            command_reject <= 0; command_complete <= 0;
            if (command_valid && state != WAIT_COMMAND) begin
                // A7 polls remain allowed while busy; premature A6 gets no ACK.
                command_error <= 4; command_reject <= 1;
            end
            case (state)
                WAIT_COMMAND: if (command_valid) begin
                    op_code <= command_code; op_seq <= command_seq;
                    op_length <= command_length; op_crc <= command_crc;
                    read_index <= 0; replay_mismatch <= 0;
                    if (command_code < 8'h10 || command_code > 8'h13) reject(3);
                    else if (ack_valid && command_seq == last_map_seq) begin
                        if (command_code != last_map_cmd || command_length != last_length || command_crc != last_crc)
                            reject(4);
                        else if (command_length == 0) begin
                            command_error <= 0; command_complete <= 1;
                        end else begin read_kind <= CHECK_REPLAY; state <= READ_WAIT; end
                    end else if ((command_code == 8'h11 || command_code == 8'h12) && map_state != 1) reject(9);
                    else if (command_code != 8'h10 && ack_valid && command_seq != last_map_seq + 16'd1) reject(4);
                    else case (command_code)
                        8'h10: begin
                            if (command_length < 26 || command_length > 90) reject(6);
                            else begin
                                candidate_header <= 0; candidate_gate <= 0; gate_index <= 0; gate_byte <= 0;
                                read_kind <= BEGIN_BYTES; state <= READ_WAIT;
                            end
                        end
                        8'h11: begin read_kind <= DATA_HEADER; state <= READ_WAIT; end
                        8'h12: begin
                            if (command_length != 0) reject(6);
                            else if (next_offset != 4800) reject(8);
                            else begin verify_index <= 0; verify_crc <= 16'hffff; state <= VERIFY_WAIT; end
                        end
                        8'h13: begin
                            if (command_length != 0) reject(6);
                            else begin
                                map_state <= 0; next_offset <= 0; map_crc <= 0;
                                // Keep old metadata stable until the renderer
                                // blanks. map_state invalidates it for new use.
                                running_crc <= 16'hffff;
                                // op registers latch on this edge; ACK next edge.
                                state <= WAIT_COMMIT;
                            end
                        end
                        default: reject(3);
                    endcase
                end
                READ_WAIT: state <= READ_CAPTURE;
                READ_CAPTURE: case (read_kind)
                    BEGIN_BYTES: begin
                        read_index <= read_index + 1'b1;
                        if (read_index < 18) begin
                            candidate_header <= {candidate_header[135:0], payload_data};
                            state <= READ_WAIT;
                        end else begin
                            candidate_gate <= received_gate;
                            if (gate_byte == 7) begin gate_byte <= 0; state <= SELECT_GATE; end
                            else begin gate_byte <= gate_byte + 1'b1; state <= READ_WAIT; end
                        end
                    end
                    INSTALL_BEGIN: begin
                        if (read_index < 18)
                            active_header <= {active_header[135:0], payload_data};
                        else begin
                            candidate_gate <= received_gate;
                            if (gate_byte == 7) begin
                                active_gates[gate_index] <= packed_gate;
                                gate_index <= gate_index + 1'b1; gate_byte <= 0;
                            end else gate_byte <= gate_byte + 1'b1;
                        end
                        if ({8'b0,read_index} + 16'd1 == op_length) acknowledge();
                        else begin read_index <= read_index + 1'b1; state <= READ_WAIT; end
                    end
                    DATA_HEADER: begin
                        case (read_index)
                            0: op_offset[15:8] <= payload_data;
                            1: op_offset[7:0] <= payload_data;
                            2: op_count <= payload_data;
                            default: ;
                        endcase
                        if (read_index == 2) state <= VALIDATE_DATA;
                        else begin read_index <= read_index + 1'b1; state <= READ_WAIT; end
                    end
                    DATA_BYTES: begin
                        running_crc <= crc_next;
                        if ({8'b0,read_index} + 16'd1 == op_length) begin
                            next_offset <= next_offset + {8'b0,op_count};
                            if (next_offset + {8'b0,op_count} == 4800) map_crc <= crc_next;
                            read_index <= 0; read_kind <= SAVE_REPLAY; state <= READ_WAIT;
                        end else begin read_index <= read_index + 1'b1; state <= READ_WAIT; end
                    end
                    SAVE_REPLAY: begin
                        if ({8'b0,read_index} + 16'd1 == op_length) begin
                            if (op_code == 8'h10) state <= WAIT_BEGIN_BLANK;
                            else acknowledge();
                        end
                        else begin read_index <= read_index + 1'b1; state <= READ_WAIT; end
                    end
                    CHECK_REPLAY: begin
                        replay_mismatch <= replay_mismatch || payload_data != replay_data;
                        if ({8'b0,read_index} + 16'd1 == op_length) begin
                            if (replay_mismatch || payload_data != replay_data) reject(4);
                            else begin command_error <= 0; command_complete <= 1; state <= WAIT_COMMAND; end
                        end else begin read_index <= read_index + 1'b1; state <= READ_WAIT; end
                    end
                    default: reject(8);
                endcase
                // Break the formerly critical mux -> comparisons -> state/
                // register-enable path into three independent clock stages.
                SELECT_GATE: begin
                    header_valid_q <= header_valid;
                    state <= CHECK_GATE;
                end
                CHECK_GATE: begin
                    gate_valid_q <= gate_valid;
                    state <= VALIDATE_BEGIN;
                end
                VALIDATE_BEGIN: begin
                    if (!header_valid_q || !gate_valid_q) reject(8);
                    else if (gate_index == candidate_header[103:96]) begin
                        map_id <= candidate_header[143:136];
                        map_state <= 1; next_offset <= 0; map_crc <= 0; running_crc <= 16'hffff;
                        read_index <= 0; read_kind <= SAVE_REPLAY; state <= READ_WAIT;
                    end else begin gate_index <= gate_index + 1'b1; state <= READ_WAIT; end
                end
                VALIDATE_DATA: begin
                    if (op_count == 0 || op_count > 128 || op_length != {8'b0,op_count} + 16'd3) reject(6);
                    else if (op_offset != next_offset) reject(5);
                    else if ({1'b0,op_offset} + {9'b0,op_count} > 17'd4800) reject(8);
                    else begin read_index <= 3; read_kind <= DATA_BYTES; state <= READ_WAIT; end
                end
                VERIFY_WAIT: state <= VERIFY_CAPTURE;
                VERIFY_CAPTURE: begin
                    verify_crc <= crc_next;
                    if (verify_index == 4799) begin
                        state <= VERIFY_RESULT;
                    end else begin verify_index <= verify_index + 1'b1; state <= VERIFY_WAIT; end
                end
                VERIFY_RESULT: begin
                    map_crc <= verify_crc;
                    if (verify_crc != map_metadata[591:576]) begin map_state <= 3; reject(7); end
                    else state <= WAIT_COMMIT;
                end
                WAIT_COMMIT: begin
                    if (op_code == 8'h13) acknowledge();
                    else if (vblank_tick) begin map_state <= 2; acknowledge(); end
                end
                // A new map must not overwrite the displayed RAM before the
                // renderer has blanked at a frame boundary. ACK permits DATA.
                WAIT_BEGIN_BLANK: if (vblank_tick) begin
                    // Install only after the renderer blanks. The packet RAM
                    // cannot be reused by the sender until this BEGIN ACK.
                    read_index <= 0; gate_index <= 0; gate_byte <= 0;
                    candidate_gate <= 0; read_kind <= INSTALL_BEGIN; state <= READ_WAIT;
                end
                default: state <= WAIT_COMMAND;
            endcase
        end
    end
endmodule
