// 3x5 glyphs at 2x scale. Four registered pixel stages align with race_scene.
// Infield rows: "LAP xxx.xx" and "C1 -xxx.xx" (F at the finish).
module race_time_hud (
    input logic clk, enable, split_visible, ahead,
    input logic signed [10:0] sx, sy,
    input logic [3:0] split_gate,
    input logic [19:0] lap_digits, delta_digits,
    output logic opaque,
    output logic [23:0] rgb
);
    localparam logic [4:0] L=10, A=11, P=12, C=13, F=14, DOT=15,
        PLUS=16, MINUS=17, SPACE=18;
    function automatic logic [14:0] glyph(input logic [4:0] id);
        case(id)
            0: glyph=15'b111_101_101_101_111;
            1: glyph=15'b010_110_010_010_111;
            2: glyph=15'b111_001_111_100_111;
            3: glyph=15'b111_001_111_001_111;
            4: glyph=15'b101_101_111_001_001;
            5: glyph=15'b111_100_111_001_111;
            6: glyph=15'b111_100_111_101_111;
            7: glyph=15'b111_001_010_010_010;
            8: glyph=15'b111_101_111_101_111;
            9: glyph=15'b111_101_111_001_111;
            L: glyph=15'b100_100_100_100_111;
            A: glyph=15'b010_101_111_101_101;
            P: glyph=15'b110_101_110_100_100;
            C: glyph=15'b111_100_100_100_111;
            F: glyph=15'b111_100_110_100_100;
            DOT: glyph=15'b000_000_000_000_010;
            PLUS: glyph=15'b000_010_111_010_000;
            MINUS: glyph=15'b000_000_111_000_000;
            default: glyph=0;
        endcase
    endfunction

    wire split_row = sy[4];
    wire [19:0] digits = split_row ? delta_digits : lap_digits;
    logic [4:0] character;
    logic [14:0] bitmap;
    logic [2:0] row1,row2;
    logic [1:0] col1,col2,col3;
    logic [2:0] coverage, split_color, faster_color, glyph_row;
    always_ff @(posedge clk) begin
        coverage <= {coverage[1:0], enable && sx>=272 && sx<352 && sy>=192 && sy<224 &&
                                       (!split_row || split_visible)};
        split_color <= {split_color[1:0],split_row};
        faster_color <= {faster_color[1:0],ahead};
        // x=272 starts at character cell 2 modulo 16.
        case (sx[6:3])
            2: character <= split_row ? (split_gate==0 ? F : C) : L;
            3: character <= split_row ? (split_gate==0 ? SPACE : {1'b0,split_gate}) : A;
            4: character <= split_row ? SPACE : P;
            5: character <= split_row ? (ahead ? MINUS : PLUS) : SPACE;
            6: character <= {1'b0,digits[19:16]};
            7: character <= {1'b0,digits[15:12]};
            8: character <= {1'b0,digits[11:8]};
            9: character <= DOT;
            10: character <= {1'b0,digits[7:4]};
            11: character <= {1'b0,digits[3:0]};
            default: character <= SPACE;
        endcase
        row1 <= sy[3:1]; col1 <= sx[2:1];
        bitmap <= glyph(character); row2 <= row1; col2 <= col1;
        case (row2)
            1: glyph_row <= bitmap[14:12];
            2: glyph_row <= bitmap[11:9];
            3: glyph_row <= bitmap[8:6];
            4: glyph_row <= bitmap[5:3];
            5: glyph_row <= bitmap[2:0];
            default: glyph_row <= 0;
        endcase
        col3 <= col2;
        opaque <= coverage[2];
        if (col3 < 3 && glyph_row[2-col3]) begin
            if (!split_color[2]) rgb <= 24'hffffff;
            else rgb <= faster_color[2] ? 24'h66ff99 : 24'hffcc66;
        end else rgb <= 24'h101820;
    end
endmodule
