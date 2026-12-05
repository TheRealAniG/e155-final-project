// 3x5 glyphs at 2x scale. Four registered pixel stages align with race_scene.
// Infield rows: "LAP xxx.xx" and "C1 -xxx.xx" (F at the finish).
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
    // Keep the title, three cards, and controller hint inside that area.
    wire menu_title = sx >= 256 && sx < 384 && sy >= 176 && sy < 208;
    wire menu_help = sx >= 288 && sx < 352 && sy >= 288 && sy < 304;
    wire card_row = sy >= 232 && sy < 264;
    wire hairpin_card = sx >= 180 && sx < 264;
    wire stepped_card = sx >= 278 && sx < 362;
    wire chicane_card = sx >= 376 && sx < 460;
    wire menu_cards = card_row && (hairpin_card || stepped_card || chicane_card);
    wire highlighted = (hairpin_card && menu_slot == 1) ||
                       (stepped_card && menu_slot == 2) || (chicane_card && menu_slot == 3);
    // The labels start 14 pixels in from their card edges.
    wire [6:0] label_x = sx[6:0] - (hairpin_card ? 7'd66 : stepped_card ? 7'd36 : 7'd6);
    logic [47:0] menu_text;
    logic [2:0] menu_index;
    always_comb begin
        menu_text = {8{SPACE}};
        menu_index = sx[5:3];
        if (menu_title) begin
            menu_text = {D,I_LO,G_LO,I_LO,K_LO,A_LO,R_LO,T_LO};
            menu_index = sx[6:4];
        end else if (menu_help) begin
            menu_text = {S,W,6'd2,SPACE,P,L,A,Y};
            menu_index = sx[5:3] ^ 3'd4;
        end else if (menu_cards && sy >= 240 && sy < 256 && label_x < 56) begin
            if (hairpin_card) menu_text = {H,A,I,R,P,I,N,SPACE};
            else if (stepped_card) menu_text = {S,T,E,P,P,E,D,SPACE};
            else menu_text = {C,H,I,C,A,N,E,SPACE};
            menu_index = label_x[5:3];
        end
    end

    logic [2:0] menu_color, menu_selected, menu_card_color, menu_hint;
    logic [14:0] bitmap;
    logic [2:0] row1,row2;
    logic [1:0] col1,col2,col3;
    logic [2:0] coverage, split_color, faster_color, glyph_row;
    wire glyph_ink = col3 < 3 && glyph_row[2-col3];
    always_ff @(posedge clk) begin
        coverage <= {coverage[1:0], (menu_pixel && (menu_title || menu_cards || menu_help)) || (demo_title && sx>=256 && sx<384 && sy>=224 && sy<256) || enable && ((sx>=16 && sx<96 && sy>=0 && sy<32)
                                    || (record_panel && sy>=0 && sy<32))};
        menu_color <= {menu_color[1:0], menu_pixel};
        menu_card_color <= {menu_card_color[1:0], menu_cards};
        menu_selected <= {menu_selected[1:0], menu_cards && highlighted};
        menu_hint <= {menu_hint[1:0], menu_pixel && menu_help};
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
        if (demo_title) begin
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
        if (menu_pixel) character <= menu_text[47 - 6*menu_index -: 6];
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
        opaque <= coverage[2] && (!menu_hint[2] || glyph_ink);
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
