// Shared span painter builds the next line while the current line scans.
// Two 640-pixel, two-bit banks. Codes: transparent, white, yellow, post.
module map_overlay_renderer (
    input logic clk_pix, reset_n, load_metadata,
    input logic signed [10:0] sx, sy,
    input logic [719:0] metadata,
    output logic bounds_ready, finish_line, light_square, arch_opaque,
    output logic [23:0] arch_rgb
);
    typedef enum logic [3:0] {IDLE, CLEAR_LINE, SELECT_GATE, CALC_RECT,
        CLIP_RECT, SET_RECT, WRITE_WORD, LINE_DONE} state_t;
    state_t state;
    wire [31:0] pixel_q;
    logic [8:0] target_y, row_tag [0:1];
    logic [1:0] row_valid;
    logic [5:0] word_index, last_word;
    logic [3:0] pixel_bit;
    logic [3:0] gate_index;
    logic [1:0] rectangle;
    // MAP_BEGIN stores the finish first, then checkpoints in wire order.
    typedef struct packed {
        logic [7:0] axis, direction;
        logic [15:0] position, span_start, span_end;
    } gate_t;
    gate_t gate_q;
    wire gate_t finish_gate = metadata[575:512];
    wire [3:0] checkpoint_count = metadata[675:672];
    logic [9:0] span_lo, span_hi;
    logic pixel_valid;
    wire [6:0] paint_address = {target_y[0], word_index};
    wire valid_pixel = sx >= 0 && sx < 640 && sy >= 0 && sy < 480;
    wire [6:0] pixel_address = {sy[0], sx[9:4]};
    wire [1:0] code = {pixel_q[16+pixel_bit], pixel_q[pixel_bit]};
    wire signed [11:0] p = $signed({2'b0, gate_q.position[9:0]});
    wire signed [11:0] lo = $signed({2'b0, gate_q.span_start[9:0]});
    wire signed [11:0] hi = $signed({2'b0, gate_q.span_end[9:0]});
    logic signed [11:0] ulo, uhi, vlo, vhi, xlo, xhi, ylo, yhi;
    logic signed [11:0] raw_xlo, raw_xhi, raw_ylo, raw_yhi;
    logic row_hit;
    logic [9:0] clipped_lo, clipped_hi;
    wire clear_line = state == CLEAR_LINE;
    wire [15:0] stripe = gate_q.axis[0] ? 16'hff00 : {16{target_y[3]}};
    wire [31:0] colors = clear_line ? 32'b0 :
            rectangle != 0 ? 32'hffffffff : {stripe, ~stripe};
    wire [15:0] keep_pixel;
    for (genvar b = 0; b < 16; b++) begin : EDGE_MASK
        assign keep_pixel[b] = !clear_line &&
            ((word_index == span_lo[9:4] && b < span_lo[3:0]) ||
             (word_index == span_hi[9:4] && b >= span_hi[3:0]));
    end
    // Each EBR stores one color bit for 16 pixels. Active-low MASK_N
    // preserves neighboring pixels directly in memory on partial words.
    for (genvar plane = 0; plane < 2; plane++) begin : LINE_RAM
        PDP4K #(.DATA_WIDTH_R("16"), .DATA_WIDTH_W("16")) i_EBR (
            .CKW(clk_pix), .CKR(clk_pix), .CEW(1'b1), .CER(1'b1), .RE(1'b1),
            .WE(reset_n && !load_metadata && (clear_line || state == WRITE_WORD)),
            .ADW({4'b0, paint_address}), .ADR({4'b0, pixel_address}),
            .MASK_N(keep_pixel), .DI(colors[16*plane +: 16]), .DO(pixel_q[16*plane +: 16])
        );
    end
    // One rectangle engine: beam, first post, then second post.
    always_comb begin
        ulo = lo - 12'sd4;
        uhi = hi + 12'sd4;
        vlo = p - 12'sd3;
        vhi = p + 12'sd3;
        if (rectangle != 0) begin
            vlo = p - 12'sd8;
            vhi = p + 12'sd8;
            if (rectangle == 1) begin
                ulo = lo - 12'sd8;
                uhi = lo;
            end else begin
                ulo = hi;
                uhi = hi + 12'sd8;
            end
        end
        if (gate_q.axis[0]) begin
            xlo = ulo;
            xhi = uhi;
            ylo = vlo;
            yhi = vhi;
        end else begin
            xlo = vlo;
            xhi = vhi;
            ylo = ulo;
            yhi = uhi;
        end
        clipped_lo = raw_xlo < 0 ? 10'd0 : raw_xlo > 640 ? 10'd640 : raw_xlo[9:0];
        clipped_hi = raw_xhi < 0 ? 10'd0 : raw_xhi > 640 ? 10'd640 : raw_xhi[9:0];
    end
    always_ff @(posedge clk_pix) begin
        // Register arithmetic separately from clipping and state decisions.
        // These temporaries are consumed only after their preparation states.
        if (state == CALC_RECT) begin
            raw_xlo <= xlo;
            raw_xhi <= xhi;
            raw_ylo <= ylo;
            raw_yhi <= yhi;
        end
        pixel_bit <= sx[3:0];
        pixel_valid <= reset_n && !load_metadata && bounds_ready && valid_pixel &&
            row_valid[sy[0]] && row_tag[sy[0]] == sy[8:0];
    end
    always_ff @(posedge clk_pix or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            bounds_ready <= 0;
            row_valid <= 0;
            target_y <= 0;
            word_index <= 0;
            last_word <= 0;
            gate_index <= 0;
            rectangle <= 0;
            gate_q <= 0;
            span_lo <= 0;
            span_hi <= 0;
            row_tag[0] <= 0;
            row_tag[1] <= 0;
        end else if (load_metadata) begin
            bounds_ready <= 0;
            row_valid <= 0;
            target_y <= 0;
            word_index <= 0;
            state <= CLEAR_LINE;
        end else case (state)
            // Prepare the opposite bank while VGA reads the current row.
            IDLE: if (sx == 0 && sy >= 0 && sy < 480) begin
                target_y <= sy == 479 ? 9'd0 : sy[8:0]+9'd1;
                row_valid[~sy[0]] <= 0;
                word_index <= 0;
                state <= CLEAR_LINE;
            end
            CLEAR_LINE: if (word_index == 39) begin
                gate_index <= checkpoint_count;
                state <= checkpoint_count == 0 ? LINE_DONE : SELECT_GATE;
            end else word_index <= word_index+1'b1;

            // Test the crossbar and its two posts against the target row.
            SELECT_GATE: begin
                gate_q <= metadata[575 - gate_index*64 -: 64];
                rectangle <= 0;
                state <= CALC_RECT;
            end
            CALC_RECT: state <= CLIP_RECT;
            CLIP_RECT: begin
                span_lo <= clipped_lo;
                span_hi <= clipped_hi;
                row_hit <= $signed({3'b0, target_y}) >= raw_ylo &&
                           $signed({3'b0, target_y}) < raw_yhi;
                state <= SET_RECT;
            end
            SET_RECT: begin
                if (row_hit && span_lo < span_hi) begin
                    word_index <= span_lo[9:4];
                    last_word <= (span_hi - 10'd1) >> 4;
                    state <= WRITE_WORD;
                end else if (rectangle != 2) begin
                    rectangle <= rectangle+1'b1;
                    state <= CALC_RECT;
                end else if (gate_index != 1) begin
                    gate_index <= gate_index-1'b1;
                    state <= SELECT_GATE;
                end else state <= LINE_DONE;
            end

            // Write 16 pixel codes per clock, masking the edges of a span.
            WRITE_WORD: if (word_index != last_word) begin
                word_index <= word_index+1'b1;
            end else if (rectangle != 2) begin
                rectangle <= rectangle+1'b1;
                state <= CALC_RECT;
            end else if (gate_index != 1) begin
                gate_index <= gate_index-1'b1;
                state <= SELECT_GATE;
            end else state <= LINE_DONE;

            // A completed bank is valid only for this tagged scanline.
            LINE_DONE: begin
                row_tag[target_y[0]] <= target_y;
                row_valid[target_y[0]] <= 1;
                bounds_ready <= 1;
                state <= IDLE;
            end
            default: state <= IDLE;
        endcase
    end
    // A single finish rectangle is cheaper than another RAM plane.
    wire signed [11:0] finish_p = $signed({2'b0, finish_gate.position[9:0]});
    wire [9:0] finish_u = finish_gate.axis[0] ? sx[9:0] : sy[9:0];
    wire signed [11:0] finish_v = finish_gate.axis[0] ? $signed({1'b0, sy}) : $signed({1'b0, sx});
    always_ff @(posedge clk_pix) begin
        finish_line <= reset_n && bounds_ready && !load_metadata && valid_pixel &&
            finish_u >= finish_gate.span_start[9:0] && finish_u < finish_gate.span_end[9:0] &&
            finish_v >= finish_p - 12'sd8 && finish_v < finish_p + 12'sd8;
        light_square <= sx[3]^sy[3];
    end
    always_comb begin
        arch_opaque = pixel_valid && code != 0;
        arch_rgb = 0;
        if (pixel_valid) case (code)
            1: arch_rgb = 24'hf4f4f4;
            2: arch_rgb = 24'hffcc33;
            3: arch_rgb = 24'h242a35;
            default: ;
        endcase
    end
endmodule
