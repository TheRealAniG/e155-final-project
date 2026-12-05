// Independent pixel oracle for the 8x8 uploaded background, metadata overlays,
// and rotating car. The external RAM model has one synchronous read stage.
module tb_uploaded_scene;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, visible = 0, blank = 0;
    logic reset_n = 0, load_metadata = 0;
    wire overlay_ready;
    logic signed [10:0] sx=0, sy=0, cx=96, cy=96;
    logic signed [9:0] c=256, s=0;
    logic [719:0] metadata = 0;
    wire [12:0] address;
    logic [7:0] tile_q;
    logic [7:0] tiles [0:4799];
    logic [3:0] bitmap [0:1023];
    logic [23:0] palette [0:15], expected[0:3];
    wire [23:0] rgb;
    always #5 clk = ~clk;
    always_ff @(posedge clk) tile_q <= tiles[address];
    race_scene #(.UPLOAD_SUPPORT(1), .BITMAP("../../assets/car.mem"),
        .PALETTE("../../assets/car_palette.mem")) dut (
        .ghost_visible(1'b0), .ghost_x(10'd0), .ghost_y(10'd0),
        .clk_pix(clk), .visible(visible), .sx(sx), .sy(sy), .car_center_x(cx), .car_center_y(cy),
        .cos_q8(c), .sin_q8(s), .uploaded_mode(1'b1), .uploaded_blank(blank),
        .reset_n(reset_n), .uploaded_metadata_load(load_metadata), .uploaded_overlay_ready(overlay_ready),
        .uploaded_tile(tile_q), .uploaded_metadata(metadata), .uploaded_address(address), .rgb(rgb));

    task automatic gate(input int id, axis, position, lo, hi);
        metadata[575-id*64 -: 64] = {8'(axis),8'd1,16'(position),16'(lo),16'(hi)};
    endtask
    task automatic prepare;
        @(negedge clk); sx=-1;sy=-1;load_metadata=1;
        @(negedge clk); load_metadata=0;
        wait(overlay_ready);
        repeat(4)@(posedge clk);
    endtask
    function automatic logic [23:0] reference_pixel(input int x,y);
        logic [63:0] g;
        bit beam, post, stripe;
        int axis,p,lo,hi,dx,dy,col,row,index;
        logic [23:0] result;
        result = 24'h454951;
        if (x<8 || x>=632 || y<8 || y>=472) result=24'hd93636;
        else if (x>=72 && x<136 && y>=64 && y<96) result=24'hd9bd80;
        g=metadata[575:512]; axis=int'(g[63:56]); p=int'(g[47:32]); lo=int'(g[31:16]); hi=int'(g[15:0]);
        if ((axis==0 && x>=p-8 && x<p+8 && y>=lo && y<hi) ||
            (axis==1 && y>=p-8 && y<p+8 && x>=lo && x<hi))
            result=((x/8 + y/8)%2) ? 24'hffffff : 24'h101010;
        dx=x-int'(cx); dy=y-int'(cy);
        col=((dx*int'(c)+dy*int'(s)+128)>>>8)+16;
        row=((dy*int'(c)-dx*int'(s)+128)>>>8)+16;
        index=0;
        if(col>=0 && col<32 && row>=0 && row<32) index=int'(bitmap[row*32+col]);
        if(index!=0) result=palette[index];
        for(int id=8;id>=1;id--) begin
            if(id<=int'(metadata[679:672])) begin
                g=metadata[575-id*64 -:64]; axis=int'(g[63:56]); p=int'(g[47:32]); lo=int'(g[31:16]); hi=int'(g[15:0]);
                if(axis==1) begin
                    beam=x>=lo-4 && x<hi+4 && y>=p-3 && y<p+3;
                    post=y>=p-8 && y<p+8 && ((x>=lo-8 && x<lo)||(x>=hi && x<hi+8));
                    stripe=(x/8)%2;
                end else begin
                    beam=y>=lo-4 && y<hi+4 && x>=p-3 && x<p+3;
                    post=x>=p-8 && x<p+8 && ((y>=lo-8 && y<lo)||(y>=hi && y<hi+8));
                    stripe=(y/8)%2;
                end
                if(beam) result=stripe ? 24'hffcc33 : 24'hf4f4f4;
                if(post) result=24'h242a35;
            end
        end
        return (!visible || blank) ? 24'h000000 : result;
    endfunction
    initial begin
        $readmemh("../../assets/maps/test_upload_v1.mem",tiles);
        $readmemh("../../assets/car.mem",bitmap);
        $readmemh("../../assets/car_palette.mem",palette);
        gate(0,0,144,64,128);
        #2; reset_n=1; prepare();
        for(int n=0;n<614400;n++) begin
            if(n==307200) begin
                visible=0;
                metadata[679:672]=8;
                for(int id=0;id<=8;id++) gate(id,id%2,64+id*32,32,448);
                prepare();
            end
            @(negedge clk);
            if(n<307200) begin sx=11'(n%640); sy=11'(n/640); end
            else begin
                // Scan a second full raster with all eight checkpoints.
                // No hblank padding: preparation must finish in 640 clocks.
                sx=11'((n-307200)%640); sy=11'((n-307200)/640);
            end
            case(n%5)
                0: begin c=256;s=0;end
                1: begin c=0;s=256;end
                2: begin c=-256;s=0;end
                3: begin c=0;s=-256;end
                4: begin c=181;s=181;end
            endcase
            visible=n%17!=0; blank=n%333==0;
            #1;
            if(address !== 13'((int'(sy)/8)*80+int'(sx)/8)) $fatal(1,"8x8 address mismatch");
            for(int i=3;i>0;i--) expected[i]=expected[i-1];
            expected[0]=reference_pixel(int'(sx),int'(sy));
            @(posedge clk); #1;
            if(n>=3 && (n<307200 || n>=307203) && rgb !== expected[3])
                $fatal(1,"Uploaded pixel %0d got %h expected %h",n,rgb,expected[3]);
        end
        // Color is independent of terrain: all four lower-bit variants match.
        cx=-100;cy=-100; metadata=0; gate(0,0,600,300,400);
        prepare();
        visible=1;blank=0; sx=16;sy=16;
        for(int terrain=0;terrain<4;terrain++) begin
            @(negedge clk); tiles[162]=8'((2<<2)|terrain);
            repeat(5) @(posedge clk); #1;
            if(rgb !== 24'hd9bd80) $fatal(1,"Terrain bits changed tile color");
        end
        // Out-of-range raster coordinates must not index outside the map.
        @(negedge clk); sx=-1;sy=0;visible=0; #1;
        if(address !== 0) $fatal(1,"Negative raster address");
        repeat(5) @(posedge clk); #1;
        if(rgb !== 0) $fatal(1,"Offscreen blanking");
        $display("PASS: 614400 uploaded pixels, 8x8 addressing, MCU fixture, palette, sprite rotations, scanline gates and blanking");
        $finish;
    end
endmodule
