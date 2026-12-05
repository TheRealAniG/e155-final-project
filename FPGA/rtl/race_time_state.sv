// Display snapshots are copied on packet completion and formatted in vertical blank.
module race_time_state (
    input logic clk, reset_n, map_ready, start, vblank_tick,
    input logic [7:0] map_id, payload_data,
    output logic reading,
    output logic [7:0] payload_address,
    output logic active,
    output logic [41:0] pose,
    output logic [19:0] lap_digits, delta_digits, // packed BCD seconds xxx.xx
    input logic [2:0] record_row,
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

    typedef enum logic [2:0] {IDLE, FETCH, DECODE, START_CONVERT, CONVERT, SAVE_DIGITS} state_t;
    state_t state;
    logic [5:0] field_index;
    logic racing;
    logic [19:0] time_ms, binary_ms;
    logic overflow_ms, all_ones;
    logic [23:0] bcd, adjusted;
    logic [4:0] remaining;
    logic [19:0] records [0:4]; // last, best, ranks 1..3
    assign record_digits = records[record_row];
    always_comb begin
        adjusted = bcd;
        for (int i=0; i<6; i++)
            if (bcd[4*i +: 4] >= 5) adjusted[4*i +: 4] = bcd[4*i +: 4] + 4'd3;
    end

    // The registered read and both 20-cycle decimal conversions finish in
    // vertical blank, well before VGA resumes scanning the first visible row.
    always_ff @(posedge clk) begin
        if (!reset_n) begin
            state <= IDLE; active <= 0; split_visible <= 0;
        end else case (state)
            IDLE: if (vblank_tick) begin
                if (!map_ready || !snapshot_valid) begin
                    active <= 0; split_visible <= 0;
                end else begin
                    display_bank <= !write_bank; index <= 0; state <= FETCH;
                end
            end
            FETCH: begin
                field_index <= index;
                index <= index+1'b1;
                state <= DECODE;
            end
            DECODE: begin
                index <= index+1'b1; field_index <= field_index+1'b1;
                case (field_index)
                    0: begin
                        racing <= field==2;
                        if (field<2) begin active<=0; split_visible<=0; end
                    end
                    1: begin
                        if (!racing || field!=map_id) state<=IDLE;
                    end
                    // Write visible registers only during the vertical porch.
                    4: pose[41:39] <= field[2:0];
                    5: pose[38:31] <= field;
                    6: pose[30:28] <= field[2:0];
                    7: pose[27:20] <= field;
                    8: pose[19:18] <= field[1:0];
                    9: pose[17:10] <= field;
                    10: pose[9:8] <= field[1:0];
                    11: pose[7:0] <= field;
                    12,18,22,27,34,38,42: begin
                        time_ms <= {12'b0,field}; overflow_ms <= |field; all_ones <= &field;
                    end
                    13,19,23,28,35,39,43: begin
                        time_ms <= {time_ms[11:0],field};
                        overflow_ms <= overflow_ms || |field[7:4];
                        all_ones <= all_ones && (&field);
                    end
                    14,20,24,29,36,40,44: begin
                        time_ms <= {time_ms[11:0],field}; all_ones <= all_ones && (&field);
                    end
                    15,21,25,30,37,41,45: begin
                        time_ms <= {time_ms[11:0],field}; all_ones <= all_ones && (&field);
                        state <= START_CONVERT;
                    end
                    26: begin split_gate <= field[3:0]; split_visible <= field != 8'hff; end
                    46: begin ahead <= field[0]; active <= 1; state <= IDLE; end
                    default: ;
                endcase
            end
            START_CONVERT: begin
                binary_ms <= overflow_ms || time_ms>999999 ? 20'd999999 : time_ms[19:0];
                remaining <= 20; bcd <= 0; state <= CONVERT;
            end
            CONVERT: begin
                bcd <= {adjusted[22:0],binary_ms[19]};
                binary_ms <= binary_ms << 1;
                remaining <= remaining-1'b1;
                if (remaining == 1) state <= SAVE_DIGITS;
            end
            SAVE_DIGITS: begin
                // field_index already points past the converted field. Re-prime
                // the synchronous snapshot read before continuing the scan.
                case (field_index)
                    16: lap_digits <= bcd[23:4];
                    31: delta_digits <= all_ones ? 20'hfffff : bcd[23:4];
                    22: records[0] <= all_ones ? 20'hfffff : bcd[23:4];
                    26: records[1] <= all_ones ? 20'hfffff : bcd[23:4];
                    38: records[2] <= all_ones ? 20'hfffff : bcd[23:4];
                    42: records[3] <= all_ones ? 20'hfffff : bcd[23:4];
                    46: records[4] <= all_ones ? 20'hfffff : bcd[23:4];
                    default: ;
                endcase
                index <= field_index; state <= FETCH;
            end
            default: state <= IDLE;
        endcase
    end
endmodule
