// Save the compact prefix of each validated DISPLAY_STATE into alternate EBR
// banks. At vblank, decode the latest complete bank. A new 56-byte SPI frame
// takes much longer than the 34 clocks needed to consume the selected bank.
module race_time_state #(
    parameter logic [15:0] CP1_MS=5000, CP2_MS=10000, CP3_MS=15000, FINISH_MS=20000
) (
    input logic clk, reset_n, map_ready, start, vblank_tick,
    input logic [7:0] map_id, payload_data,
    output logic reading,
    output logic [7:0] payload_address,
    output logic active,
    output logic [41:0] pose,
    output logic [19:0] lap_digits, delta_digits, // packed BCD seconds xxx.xx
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
                if (copy_index == 32) begin
                    write_bank <= !write_bank; snapshot_valid <= 1; copy_state <= WAIT_PACKET;
                end
            end
            default: copy_state <= WAIT_PACKET;
        endcase
    end

    typedef enum logic [3:0] {IDLE, FETCH, DECODE, START_CONVERT, CONVERT,
        SAVE_DIGITS, SUBTRACT_TARGET, ABS_DELTA, PUBLISH} state_t;
    state_t state;
    logic [5:0] field_index;
    logic racing;
    logic [20:0] time_ms;
    logic overflow_ms, all_ones;
    logic [7:0] gate;
    logic [15:0] event_seq, shown_event, reference_ms;
    logic [21:0] difference_ms;
    logic have_reference, shown_valid;
    logic [7:0] popup_frames;
    logic [19:0] binary_ms;
    logic [23:0] bcd, adjusted;
    logic [4:0] remaining;
    logic converting_delta;
    assign split_visible = active && popup_frames != 0;

    always_comb begin
        have_reference = map_id == 0;
        case (gate)
            0: reference_ms = FINISH_MS;
            1: reference_ms = CP1_MS;
            2: reference_ms = CP2_MS;
            3: reference_ms = CP3_MS;
            default: begin have_reference = 0; reference_ms = 0; end
        endcase
        adjusted = bcd;
        for (int i=0; i<6; i++)
            if (bcd[4*i +: 4] >= 5) adjusted[4*i +: 4] = bcd[4*i +: 4] + 4'd3;
    end

    // The registered read and both 20-cycle decimal conversions finish in
    // vertical blank, well before VGA resumes scanning the first visible row.
    always_ff @(posedge clk) begin
        if (!reset_n) begin
            state <= IDLE; active <= 0; shown_valid <= 0; popup_frames <= 0;
        end else case (state)
            IDLE: if (vblank_tick) begin
                if (!map_ready || !snapshot_valid) begin
                    active <= 0; shown_valid <= 0; popup_frames <= 0;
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
                        if (field<2) begin active<=0; shown_valid<=0; popup_frames<=0; end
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
                    12,27: begin
                        time_ms <= {13'b0,field}; overflow_ms <= |field;
                        all_ones <= &field;
                    end
                    13,28: begin
                        time_ms <= {time_ms[12:0],field};
                        overflow_ms <= overflow_ms || |field[7:5];
                        all_ones <= all_ones && (&field);
                    end
                    14,15,29,30: begin
                        time_ms <= {time_ms[12:0],field};
                        all_ones <= all_ones && (&field);
                        if (field_index==15) begin converting_delta<=0; state<=START_CONVERT; end
                    end
                    26: gate <= field;
                    31: event_seq[15:8] <= field;
                    32: begin event_seq[7:0] <= field; state<=SUBTRACT_TARGET; end
                    default: ;
                endcase
            end
            SUBTRACT_TARGET: begin
                difference_ms <= {1'b0,time_ms}-{6'b0,reference_ms};
                state <= ABS_DELTA;
            end
            ABS_DELTA: begin
                ahead <= !overflow_ms && difference_ms[21];
                time_ms <= difference_ms[21] ? -difference_ms[20:0] : difference_ms[20:0];
                converting_delta <= 1; state <= START_CONVERT;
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
                if (converting_delta) begin delta_digits <= bcd[23:4]; state <= PUBLISH; end
                else begin lap_digits <= bcd[23:4]; index <= 26; state <= FETCH; end
            end
            PUBLISH: begin
                active <= 1; split_gate <= gate[3:0];
                if (!have_reference || all_ones) begin
                    shown_valid <= 0; popup_frames <= 0;
                end else if (!shown_valid || event_seq != shown_event) begin
                    shown_valid <= 1; shown_event <= event_seq; popup_frames <= 171;
                end else if (popup_frames != 0) popup_frames <= popup_frames-1'b1;
                state <= IDLE;
            end
            default: state <= IDLE;
        endcase
    end
endmodule
