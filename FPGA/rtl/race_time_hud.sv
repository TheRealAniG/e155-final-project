// 3x5 glyphs at 2x scale. Four registered pixel stages align with race_scene.
// The same glyph lookup draws the title, map selector, lap/split and LAST/BEST.
module race_time_hud (
    input logic clk, enable, demo_title, split_visible, ahead,
    input logic menu_pixel,
    input logic [1:0] menu_slot,
    input logic signed [10:0] sx, sy,
    input logic [3:0] split_gate,
    input logic [19:0] lap_digits, delta_digits, record_digits,
    output logic record_row,
    output logic opaque,
    output logic [23:0] rgb
);
    localparam logic [5:0] L=10, A=11, P=12, C=13, F=14, DOT=15,
        PLUS=16, MINUS=17, SPACE=18, S=19, T=20, B=21, E=22, R=23, D=24, I_LO=25, G_LO=26, K_LO=27, A_LO=28, R_LO=29, T_LO=30,
        H=31, I=32, N=33, W=34, Y=35;
    function automatic logic [14:0] glyph(input logic [5:0] id);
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
            S: glyph=15'b111_100_111_001_111;
            T: glyph=15'b111_010_010_010_010;
            B: glyph=15'b110_101_110_101_110;
            E: glyph=15'b111_100_110_100_111;
            R: glyph=15'b110_101_110_101_101;
            D: glyph=15'b110_101_101_101_110;
            I_LO: glyph=15'b010_000_010_010_010;
            G_LO: glyph=15'b000_111_101_001_111;
            K_LO: glyph=15'b100_100_101_110_101;
            A_LO: glyph=15'b000_011_001_111_111;
            R_LO: glyph=15'b000_000_110_100_100;
            T_LO: glyph=15'b010_111_010_010_011;
            H: glyph=15'b101_101_111_101_101;
            I: glyph=15'b111_010_010_010_111;
            N: glyph=15'b101_111_111_111_101;
            W: glyph=15'b101_101_111_111_101;
            Y: glyph=15'b101_101_010_010_010;
            DOT: glyph=15'b000_000_000_000_010;
            PLUS: glyph=15'b000_010_111_010_000;
            MINUS: glyph=15'b000_000_111_000_000;
            default: glyph=0;
        endcase
    endfunction

    wire record_panel = sx>=544 && sx<624;
    assign record_row = !sy[4];
    wire split_row = !record_panel && sy[4];
    wire [19:0] digits = record_panel ? record_digits : split_row ? delta_digits : lap_digits;
    function automatic logic [5:0] numeral(input logic [3:0] digit);
        return digit == 15 ? MINUS : {2'b0,digit};
    endfunction
    logic [5:0] character;
    // The demo track's grass spans X=[160,480), Y=[160,320).
    // Keep the title and three cards inside that area.
    wire menu_title = sx >= 256 && sx < 384 && sy >= 176 && sy < 208;
    wire card_row = sy >= 232 && sy < 264;
    wire hairpin_card = sx >= 180 && sx < 264;
    wire stepped_card = sx >= 278 && sx < 362;
    wire chicane_card = sx >= 376 && sx < 460;
    wire menu_cards = card_row && (hairpin_card || stepped_card || chicane_card);
    wire highlighted = (hairpin_card && menu_slot == 1) ||
                       (stepped_card && menu_slot == 2) || (chicane_card && menu_slot == 3);
    // Seven 8-pixel cells centered in each 84-pixel card.
    wire [10:0] label_start = hairpin_card ? 11'd194 : stepped_card ? 11'd292 : 11'd390;
    wire [10:0] label_x = sx - label_start;
    wire inside_label = menu_cards && label_x < 56 && sy >= 240 && sy < 256;
    logic [5:0] map_character;
    always_comb begin
        map_character = SPACE;
        if (inside_label) begin
            case (label_x[5:3])
                0: map_character = hairpin_card ? H : stepped_card ? S : C;
                1: map_character = hairpin_card ? A : stepped_card ? T : H;
                2: map_character = hairpin_card ? I : stepped_card ? E : I;
                3: map_character = hairpin_card ? R : stepped_card ? P : C;
                4: map_character = hairpin_card ? P : stepped_card ? P : A;
                5: map_character = hairpin_card ? I : stepped_card ? E : N;
                6: map_character = hairpin_card ? N : stepped_card ? D : E;
                default: map_character = SPACE;
            endcase
        end
    end

    logic [2:0] menu_color, menu_selected, menu_card_color;
    logic [14:0] bitmap;
    logic [2:0] row1,row2;
    logic [1:0] col1,col2,col3;
    logic [2:0] coverage, split_color, faster_color, glyph_row;
    wire glyph_ink = col3 < 3 && glyph_row[2-col3];
    always_ff @(posedge clk) begin
        coverage <= {coverage[1:0], (menu_pixel && (menu_title || menu_cards)) || (demo_title && sx>=256 && sx<384 && sy>=224 && sy<256) || enable && ((sx>=16 && sx<96 && sy>=0 && sy<32)
                                    || (record_panel && sy>=0 && sy<32))};
        menu_color <= {menu_color[1:0], menu_pixel};
        menu_card_color <= {menu_card_color[1:0], menu_cards};
        menu_selected <= {menu_selected[1:0], menu_cards && highlighted};
        split_color <= {split_color[1:0],enable && split_row};
        faster_color <= {faster_color[1:0],ahead};
        // x=16 starts at character cell 2 modulo 16.
        case (sx[6:3] - (record_panel ? 4'd2 : 4'd0))
            2: character <= record_panel ? (record_row ? B : L)
                                         : split_row ? (split_gate==0 ? F : C) : L;
            3: character <= record_panel ? (record_row ? E : A)
                                         : split_row ? (split_gate==0 ? SPACE : {2'b0,split_gate}) : A;
            4: character <= record_panel ? S : split_row ? SPACE : P;
            5: character <= record_panel ? T
                                         : split_row && digits[3:0]!=15 ? (ahead ? MINUS : PLUS) : SPACE;
            6: character <= numeral(digits[19:16]);
            7: character <= numeral(digits[15:12]);
            8: character <= numeral(digits[11:8]);
            9: character <= DOT;
            10: character <= numeral(digits[7:4]);
            11: character <= numeral(digits[3:0]);
            default: character <= SPACE;
        endcase
        if (menu_pixel) character <= map_character;
        if (demo_title || (menu_pixel && menu_title)) begin
            case (sx[6:4])
                0: character <= D;
                1,3: character <= I_LO;
                2: character <= G_LO;
                4: character <= K_LO;
                5: character <= A_LO;
                6: character <= R_LO;
                7: character <= T_LO;
            endcase
        end
        row1 <= menu_pixel && menu_title ? (sy[4:2] ^ 3'd4) :
                demo_title && !menu_pixel ? sy[4:2] : sy[3:1];
        col1 <= (menu_pixel && menu_title) || (demo_title && !menu_pixel) ? sx[3:2] :
                menu_pixel && menu_cards ? label_x[2:1] : sx[2:1];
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
        if (menu_color[2]) begin
            if (glyph_ink) rgb <= menu_selected[2] ? 24'h101820 : 24'hffffff;
            else if (menu_selected[2]) rgb <= 24'hf2c35b;
            else if (menu_card_color[2]) rgb <= 24'h263b48;
            else rgb <= 24'h101820;
        end else if ((!split_color[2] || split_visible) && glyph_ink) begin
            if (!split_color[2]) rgb <= 24'h101820;
            else rgb <= faster_color[2] ? 24'h006633 : 24'h993300;
        end else rgb <= 24'hffffff;
    end
endmodule
