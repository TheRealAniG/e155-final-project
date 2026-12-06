// Display snapshots are copied on packet completion and formatted in vertical blank.
module race_time_state (
    input logic clk, reset_n, map_ready, start, vblank_tick,
    input logic [7:0] map_id, payload_data,
    output logic reading,
    output logic [7:0] payload_address,
    output logic active,
    output logic [41:0] pose,
    output logic ghost_visible,
    output logic [9:0] ghost_x, ghost_y,
    output logic signed [9:0] ghost_cos, ghost_sin,
    output logic [19:0] lap_digits, delta_digits, // packed BCD seconds xxx.xx
    input logic record_row,
    output logic [19:0] record_digits,
    output logic [3:0] split_gate,
    output logic split_visible, ahead
);
    typedef enum logic [1:0] {WAIT_PACKET, PRIME, COPY} copy_state_t;
    copy_state_t copy_state;
    logic [5:0] copy_index, index;
    logic write_bank, display_bank, snapshot_valid;
    (* syn_ramstyle="block_ram" *) logic [7:0] snapshots[0:127];
    logic [7:0] field;
    assign reading = copy_state != WAIT_PACKET;
    assign payload_address = copy_state == PRIME ? 8'd0 : {2'b0,copy_index}+8'd1;

    always_ff @(posedge clk) begin
        if (copy_state == COPY && map_ready)
            snapshots[{write_bank,copy_index}] <= payload_data;
        field <= snapshots[{display_bank,index}];
    end
    always_ff @(posedge clk) begin
        if (!reset_n || !map_ready) begin
            copy_state <= WAIT_PACKET; write_bank <= 0; snapshot_valid <= 0;
        end else case (copy_state)
            WAIT_PACKET: if (start) begin copy_index <= 0; copy_state <= PRIME; end
            PRIME: copy_state <= COPY;
            COPY: begin
                copy_index <= copy_index+1'b1;
                if (copy_index == 46) begin
                    write_bank <= !write_bank; snapshot_valid <= 1; copy_state <= WAIT_PACKET;
                end
            end
            default: copy_state <= WAIT_PACKET;
        endcase
    end

    // Each byte has a fixed 32-clock slot. Phase 0 reads the snapshot EBR,
    // phase 1 consumes the byte. At the end of a time field the remaining
    // clocks suffice to convert its milliseconds to six decimal digits.
    logic scanning, racing, matches_map;
    logic [4:0] phase;
    logic [31:0] milliseconds;
    logic [19:0] binary_ms;
    logic [23:0] bcd, adjusted;
    wire [19:0] digits = (&milliseconds) ? 20'hfffff : bcd[23:4];
    logic [19:0] records [0:1];
    assign record_digits = records[record_row];

    always_comb begin
        adjusted = bcd;
        for (int i=0; i<6; i++)
            if (bcd[4*i +: 4] >= 5) adjusted[4*i +: 4] = bcd[4*i +: 4] + 4'd3;
    end

    always_ff @(posedge clk) begin
        if (!reset_n || !map_ready) begin
            scanning <= 0;
            ghost_visible <= 0;
            active <= 0;
            split_visible <= 0;
        end else if (vblank_tick && snapshot_valid) begin
            display_bank <= !write_bank;
            scanning <= 1;
            phase <= 0;
            index <= 0;
        end else if (scanning) begin
            phase <= phase + 1'b1;
            if (phase == 31) begin
                index <= index + 1'b1;
                if (index == 46) scanning <= 0;
            end
            if (phase == 1) begin
                milliseconds <= {milliseconds[23:0], field};
                if (index == 0) begin
                    racing <= field == 2;
                    if (field < 2) begin active <= 0; split_visible <= 0; end
                end
                if (index == 1) matches_map <= racing && field == map_id;
                if (matches_map) begin
                    case (index)
                        4: pose[41:39] <= field[2:0];
                        5: pose[38:31] <= field;
                        6: pose[30:28] <= field[2:0];
                        7: pose[27:20] <= field;
                        8: pose[19:18] <= field[1:0];
                        9: pose[17:10] <= field;
                        10: pose[9:8] <= field[1:0];
                        11: pose[7:0] <= field;
                        26: begin split_gate <= field[3:0]; split_visible <= field != 8'hff; end
                        33: ghost_visible <= field == 1;
                        34: ghost_x[9:8] <= field[1:0];
                        35: ghost_x[7:0] <= field;
                        36: ghost_y[9:8] <= field[1:0];
                        37: ghost_y[7:0] <= field;
                        38: ghost_cos[9:8] <= field[1:0];
                        39: ghost_cos[7:0] <= field;
                        40: ghost_sin[9:8] <= field[1:0];
                        41: ghost_sin[7:0] <= field;
                        46: begin ahead <= field[0]; active <= 1; end
                        default: ;
                    endcase
                end
            end
            if (phase == 2) begin
                binary_ms <= milliseconds > 999999 ? 20'd999999 : milliseconds[19:0];
                bcd <= 0;
            end else if (phase >= 3 && phase <= 22) begin
                binary_ms <= binary_ms << 1;
                bcd <= {adjusted[22:0], binary_ms[19]};
            end
            if (phase == 23 && matches_map) begin
                case (index)
                    15: lap_digits <= bcd[23:4];
                    21: records[0] <= digits;
                    25: records[1] <= digits;
                    30: delta_digits <= digits;
                    default: ;
                endcase
            end
        end
    end
endmodule
