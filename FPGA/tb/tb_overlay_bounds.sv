// Compare the prepared-bounds renderer with the original signed geometry.
// Includes all screen pixels, edge clipping, intersecting gates/priority,
// zero checkpoints, metadata reload, and restart during preparation.
module tb_overlay_bounds;
    timeunit 1ns; timeprecision 1ps;
    logic clk_pix=0, reset_n=0, load_metadata=0;
    logic signed [10:0] sx=0, sy=0;
    logic [719:0] metadata=0;
    wire bounds_ready, finish_line, light_square, arch_opaque;
    wire [23:0] arch_rgb;
    int checked=0;
    int last_y=-10, last_x=-10, busy_cycles=0, max_busy_cycles=0;
    always #5 clk_pix=~clk_pix;
    map_overlay_renderer dut (.*);
    always @(negedge clk_pix) begin
        if (!reset_n || load_metadata || dut.state == 0) busy_cycles=0;
        else begin
            busy_cycles++;
            if(busy_cycles>max_busy_cycles) max_busy_cycles=busy_cycles;
            if(busy_cycles>600) $fatal(1,"Scanline preparation exceeded 600 clocks");
        end
    end
    task automatic gate(input int id, axis, position, lo, hi);
        metadata[575-id*64 -:64]={8'(axis),8'd1,16'(position),16'(lo),16'(hi)};
    endtask
    task automatic prepare;
        int cycles;
        @(negedge clk_pix);sx=-1;sy=-1;load_metadata=1;
        @(negedge clk_pix);load_metadata=0;
        cycles=0;
        while(!bounds_ready)begin
            @(negedge clk_pix);cycles++;
            if(cycles>600)$fatal(1,"Scanline preparation timeout");
        end
        last_y=-10;last_x=-10;
    endtask
    task automatic check(input int x,y);
        logic [63:0] g;
        logic ef,el,eo,beam,post,stripe;
        logic [23:0] ergb;
        int axis,p,lo,hi;
        // Random probes must first scan the preceding line. A sequential
        // raster gets no extra clocks: the painter must meet its deadline.
        if(x>=0&&x<640&&y>=0&&y<480 &&
           (!dut.row_valid[y%2] || dut.row_tag[y%2] != y)) begin
            if(x==0 && last_x==639 && y==last_y+1)
                $fatal(1,"Scanline %0d missed its raster deadline",y);
            @(negedge clk_pix);sx=0;sy=11'(y==0 ? 479 : y-1);
            @(negedge clk_pix);sx=-1;sy=-1;
            repeat(600)@(negedge clk_pix);
        end
        @(negedge clk_pix);sx=11'(x);sy=11'(y);
        el=sx[3]^sy[3];eo=0;ergb=0;ef=0;
        if(x>=0&&x<640&&y>=0&&y<480)begin
            g=metadata[575:512];axis=int'(g[63:56]);p=int'(g[47:32]);lo=int'(g[31:16]);hi=int'(g[15:0]);
            ef=axis==0 ? x>=p-8&&x<p+8&&y>=lo&&y<hi : y>=p-8&&y<p+8&&x>=lo&&x<hi;
            for(int id=8;id>=1;id--)begin
                if(id<=int'(metadata[679:672]))begin
                    g=metadata[575-id*64 -:64];axis=int'(g[63:56]);p=int'(g[47:32]);lo=int'(g[31:16]);hi=int'(g[15:0]);
                    if(axis==1)begin
                        beam=x>=lo-4&&x<hi+4&&y>=p-3&&y<p+3;
                        post=y>=p-8&&y<p+8&&((x>=lo-8&&x<lo)||(x>=hi&&x<hi+8));
                        stripe=sx[3];
                    end else begin
                        beam=y>=lo-4&&y<hi+4&&x>=p-3&&x<p+3;
                        post=x>=p-8&&x<p+8&&((y>=lo-8&&y<lo)||(y>=hi&&y<hi+8));
                        stripe=sy[3];
                    end
                    if(beam)begin eo=1;ergb=stripe?24'hffcc33:24'hf4f4f4;end
                    if(post)begin eo=1;ergb=24'h242a35;end
                end
            end
        end
        @(posedge clk_pix);#1;
        if(finish_line!==ef||light_square!==el||arch_opaque!==eo||arch_rgb!==ergb)
            $fatal(1,"Bounds pixel (%0d,%0d): finish %b/%b arch %b/%b color %h/%h",x,y,finish_line,ef,arch_opaque,eo,arch_rgb,ergb);
        checked++;
        last_x=x;last_y=y;
    endtask
    initial begin
        #2;reset_n=1;
        metadata[679:672]=8;
        gate(0,1,0,0,640);
        gate(1,1,0,0,640);gate(2,0,639,0,480);
        gate(3,1,479,0,640);gate(4,0,0,0,480);
        gate(5,1,240,496,592);gate(6,0,320,336,432);
        gate(7,1,240,48,144);gate(8,0,320,32,448);
        prepare();
        for(int y=0;y<480;y++)for(int x=0;x<640;x++)check(x,y);
        check(-1,0);check(0,-1);check(640,0);check(0,480);
        metadata[679:672]=0;gate(0,0,639,0,480);prepare();
        for(int x=630;x<640;x++)begin check(x,0);check(x,479);end
        check(0,0);check(320,240); // Old checkpoint bounds must be disabled.
        // Interrupt an in-progress load, then fully prepare the new geometry.
        metadata[679:672]=8;
        @(negedge clk_pix);load_metadata=1;
        @(negedge clk_pix);load_metadata=0;
        repeat(5)@(negedge clk_pix);
        metadata[679:672]=1;gate(0,0,144,64,128);gate(1,0,2,3,12);
        prepare();
        for(int y=0;y<24;y++)for(int x=0;x<16;x++)check(x,y);
        check(144,64);check(151,127);check(152,128);
        // Long overlapping beams with both posts visible stress all three
        // spans per checkpoint and repeated read/modify/write of one word.
        metadata[679:672]=8;
        for(int id=1;id<=8;id++)gate(id,1,240,16,624);
        prepare();
        for(int y=0;y<480;y++)for(int x=0;x<640;x++)check(x,y);
        $display("PASS: %0d scanline overlay comparisons; max preparation %0d clocks; clipping, eight gates, priority, reload and restart",checked,max_busy_cycles);
        $finish;
    end
    initial begin #10ms;$fatal(1,"Bounds test timeout");end
endmodule
