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
 CLIP_RECT, SET_RECT, READ_WORD, WRITE_WORD, LINE_DONE} state_t;
 state_t state;
 (* syn_ramstyle = "block_ram" *) logic [63:0] pixels [0:63];
 logic [63:0] paint_q, pixel_q;
 logic [8:0] target_y, row_tag [0:1];
 logic [1:0] row_valid;
 logic [4:0] word_index, last_word, pixel_bit;
 logic [3:0] gate_index;
 logic [1:0] rectangle;
 logic [63:0] gate_q;
 logic [9:0] span_lo, span_hi;
 logic pixel_valid;
 wire [5:0] paint_address = {target_y[0],word_index};
 wire valid_pixel = sx >= 0 && sx < 640 && sy >= 0 && sy < 480;
 wire [5:0] pixel_address = {sy[0],sx[9:5]};
 wire [1:0] code = {pixel_q[32+pixel_bit],pixel_q[pixel_bit]};
 wire signed [11:0] p = $signed({2'b0,gate_q[41:32]});
 wire signed [11:0] lo = $signed({2'b0,gate_q[25:16]});
 wire signed [11:0] hi = $signed({2'b0,gate_q[9:0]});
 logic signed [11:0] ulo, uhi, vlo, vhi, xlo, xhi, ylo, yhi;
 logic signed [11:0] raw_xlo, raw_xhi, raw_ylo, raw_yhi;
 logic row_hit;
 logic [9:0] clipped_lo, clipped_hi;
 logic [5:0] first_bit, end_bit;
 logic [31:0] mask, stripe, low_plane, high_plane;
 wire [9:0] word_x = {word_index,5'b0};
 // One rectangle engine: beam, first post, then second post.
 always_comb begin
  ulo=lo-12'sd4; uhi=hi+12'sd4; vlo=p-12'sd3; vhi=p+12'sd3;
  if (rectangle != 0) begin
   vlo=p-12'sd8; vhi=p+12'sd8;
   if (rectangle == 1) begin ulo=lo-12'sd8; uhi=lo; end
   else begin ulo=hi; uhi=hi+12'sd8; end
  end
  if (gate_q[56]) begin xlo=ulo; xhi=uhi; ylo=vlo; yhi=vhi; end
  else begin xlo=vlo; xhi=vhi; ylo=ulo; yhi=uhi; end
  clipped_lo = raw_xlo < 0 ? 10'd0 : raw_xlo > 640 ? 10'd640 : raw_xlo[9:0];
  clipped_hi = raw_xhi < 0 ? 10'd0 : raw_xhi > 640 ? 10'd640 : raw_xhi[9:0];
  first_bit = span_lo <= word_x ? 6'd0 : (span_lo-word_x);
  end_bit = span_hi >= word_x+10'd32 ? 6'd32 : (span_hi-word_x);
  mask = (32'hffffffff << first_bit) & ~(32'hffffffff << end_bit);
  stripe = gate_q[56] ? 32'hff00ff00 : {32{target_y[3]}};
  low_plane = rectangle == 0 ? ~stripe : 32'hffffffff;
  high_plane = rectangle == 0 ? stripe : 32'hffffffff;
 end
 // Independent painter and VGA reads. LSE duplicates this memory to map
 // both read ports plus writes onto the device's simple dual-port EBRs.
 // No reset on EBR storage.
 always_ff @(posedge clk_pix) begin
  // Register arithmetic separately from clipping and state decisions.
  // These temporaries are consumed only after their preparation states.
  if (state == CALC_RECT) begin
   raw_xlo<=xlo; raw_xhi<=xhi; raw_ylo<=ylo; raw_yhi<=yhi;
  end
  paint_q <= pixels[paint_address];
  pixel_q <= pixels[pixel_address];
  if (reset_n && !load_metadata) begin
   if (state == CLEAR_LINE) pixels[paint_address] <= 0;
   if (state == WRITE_WORD) pixels[paint_address] <= {
    (paint_q[63:32] & ~mask) | (high_plane & mask),
    (paint_q[31:0] & ~mask) | (low_plane & mask)};
  end
  pixel_bit <= sx[4:0];
  pixel_valid <= reset_n && !load_metadata && bounds_ready && valid_pixel &&
   row_valid[sy[0]] && row_tag[sy[0]] == sy[8:0];
 end
 always_ff @(posedge clk_pix or negedge reset_n) begin
  if (!reset_n) begin
   state<=IDLE; bounds_ready<=0; row_valid<=0;
   target_y<=0; word_index<=0; last_word<=0; gate_index<=0;
   rectangle<=0; gate_q<=0; span_lo<=0; span_hi<=0;
   row_tag[0]<=0; row_tag[1]<=0;
  end else if (load_metadata) begin
   bounds_ready<=0; row_valid<=0; target_y<=0;
   word_index<=0; state<=CLEAR_LINE;
  end else case (state)
   IDLE: if (sx == 0 && sy >= 0 && sy < 480) begin
    target_y <= sy == 479 ? 9'd0 : sy[8:0]+9'd1;
    row_valid[~sy[0]]<=0; word_index<=0; state<=CLEAR_LINE;
   end
   CLEAR_LINE: if (word_index == 19) begin
    gate_index<=metadata[675:672];
    state<=metadata[675:672] == 0 ? LINE_DONE : SELECT_GATE;
   end else word_index<=word_index+1'b1;
   SELECT_GATE: begin
    gate_q<=metadata[575-gate_index*64 -:64];
    rectangle<=0; state<=CALC_RECT;
   end
   CALC_RECT: state<=CLIP_RECT;
   CLIP_RECT: begin
    span_lo<=clipped_lo; span_hi<=clipped_hi;
    row_hit<= $signed({3'b0,target_y}) >= raw_ylo &&
              $signed({3'b0,target_y}) < raw_yhi;
    state<=SET_RECT;
   end
   SET_RECT: begin
    if (row_hit && span_lo < span_hi) begin
     word_index<=span_lo[9:5]; last_word<=(span_hi-10'd1)>>5;
     state<=READ_WORD;
    end else if (rectangle != 2) begin rectangle<=rectangle+1'b1; state<=CALC_RECT; end
    else if (gate_index != 1) begin gate_index<=gate_index-1'b1; state<=SELECT_GATE; end
    else state<=LINE_DONE;
   end
   READ_WORD: state<=WRITE_WORD;
   WRITE_WORD: if (word_index != last_word) begin
    word_index<=word_index+1'b1; state<=READ_WORD;
   end else if (rectangle != 2) begin rectangle<=rectangle+1'b1; state<=CALC_RECT; end
   else if (gate_index != 1) begin gate_index<=gate_index-1'b1; state<=SELECT_GATE; end
   else state<=LINE_DONE;
   LINE_DONE: begin
    row_tag[target_y[0]]<=target_y; row_valid[target_y[0]]<=1;
    bounds_ready<=1; state<=IDLE;
   end
   default: state<=IDLE;
  endcase
 end
 // A single finish rectangle is cheaper than another RAM plane.
 wire signed [11:0] finish_p = $signed({2'b0,metadata[553:544]});
 wire [9:0] finish_u = metadata[568] ? sx[9:0] : sy[9:0];
 wire signed [11:0] finish_v = metadata[568] ? $signed({1'b0,sy}) : $signed({1'b0,sx});
 always_ff @(posedge clk_pix) begin
  finish_line <= reset_n && bounds_ready && !load_metadata && valid_pixel &&
   finish_u >= metadata[537:528] && finish_u < metadata[521:512] &&
   finish_v >= finish_p-12'sd8 && finish_v < finish_p+12'sd8;
  light_square <= sx[3]^sy[3];
 end
 always_comb begin
  arch_opaque=pixel_valid && code != 0; arch_rgb=0;
  if (pixel_valid) case (code)
   1: arch_rgb=24'hf4f4f4;
   2: arch_rgb=24'hffcc33;
   3: arch_rgb=24'h242a35;
   default: ;
  endcase
 end
endmodule
