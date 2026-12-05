//Description: Check VGA output alignment, frame timing, motion, and reset
module tb_fpga_top;
    timeunit 1ns;
    timeprecision 1ps;

    wire clk_pix = dut.clk_pix;
    logic reset_n = 1'b0;
    logic clk_12m = 0;
    logic spi_sck = 0, spi_mosi = 0, spi_cs_n = 1;
    wire spi_miso, pll_lock_debug;
    always #41.6665 clk_12m = ~clk_12m;
    logic [3:0] vga_red, vga_green, vga_blue;
    logic vga_hsync, vga_vsync;
    logic [11:0] expected_rgb;
    logic expected_hsync, expected_vsync, expected_visible;
    logic signed [10:0] frame_x, frame_y;
    int active_pixels = 0, hsync_pixels = 0, vsync_pixels = 0, ticks = 0;
    logic [7:0] upload_tiles[0:4799], upload_packet[0:159], status_reply[0:31];

    fpga_top #(
        .BITMAP("../../assets/car.mem"),
        .PALETTE("../../assets/car_palette.mem"),
        .GHOST_PALETTE("../../assets/ghost_palette.mem"),
        .MAP_FILE("../../assets/maps/rectangle.mem"),
        .UPLOAD_PALETTE("../../assets/maps/palette_v1.mem")
    ) dut (
        .reset_n(reset_n),
        .clk_12m(clk_12m),
        .spi_sck(spi_sck), .spi_mosi(spi_mosi), .spi_cs_n(spi_cs_n),
        .spi_miso(spi_miso), .pll_lock_debug(pll_lock_debug),
        .vga_red(vga_red),
        .vga_green(vga_green),
        .vga_blue(vga_blue),
        .vga_hsync(vga_hsync),
        .vga_vsync(vga_vsync)
    );


    function automatic logic [15:0] crc_byte(input logic [15:0] crc, input logic [7:0] data);
        logic [15:0] value;
        value=crc;
        for(int bit_index=7;bit_index>=0;bit_index--)
            value=value[15]^data[bit_index] ? (value<<1)^16'h1021 : value<<1;
        return value;
    endfunction
    task automatic command_header(input int cmd,seq,len);
        for(int i=0;i<160;i++) upload_packet[i]=0;
        upload_packet[0]=8'ha6; upload_packet[1]=8'(cmd);
        upload_packet[2]=8'(seq>>8); upload_packet[3]=8'(seq);
        upload_packet[4]=8'(len>>8); upload_packet[5]=8'(len);
    endtask
    task automatic exchange(input logic [7:0] tx, output logic [7:0] rx);
        rx=0;
        for(int bit_index=7;bit_index>=0;bit_index--) begin
            spi_mosi=tx[bit_index]; #200; spi_sck=1; #1;
            rx={rx[6:0],spi_miso}; #199; spi_sck=0;
        end
    endtask
    task automatic send_command(input int len);
        logic [15:0] value;
        logic [7:0] unused;
        value=16'hffff;
        for(int i=0;i<6+len;i++) value=crc_byte(value,upload_packet[i]);
        upload_packet[6+len]=value[15:8];upload_packet[7+len]=value[7:0];
        #73;spi_cs_n=0;#1000;
        for(int i=0;i<len+8;i++) exchange(upload_packet[i],unused);
        #100;spi_cs_n=1;#1000;
    endtask
    task automatic wait_ack(input int seq,cmd,offset,state);
        logic [7:0] unused;
        logic [15:0] value;
        bit found;
        found=0;
        for(int attempt=0;attempt<400;attempt++) begin
            #73;spi_cs_n=0;#1000;exchange(8'ha7,unused);
            for(int i=0;i<32;i++) exchange(0,status_reply[i]);
            #100;spi_cs_n=1;#1000;
            value=16'hffff;
            for(int i=0;i<30;i++)value=crc_byte(value,status_reply[i]);
            if({status_reply[30],status_reply[31]}!==value) $fatal(1,"Top A7 CRC");
            if({status_reply[4],status_reply[5]}==16'(seq)&&status_reply[3]==8'(cmd)&&status_reply[8]==0)begin
                found=1;break;
            end
        end
        if(!found||{status_reply[6],status_reply[7]}!==16'(offset)||status_reply[2]!==8'(state))
            $fatal(1,"Top upload ACK seq %0d: seq=%0d state=%0d error=%0d offset=%0d",seq,
                {status_reply[4],status_reply[5]},status_reply[2],status_reply[8],{status_reply[6],status_reply[7]});
    endtask
    task automatic displayed_pixel(input int x,y,input logic[11:0] wanted);
        wait(dut.sx==x&&dut.sy==y&&dut.visible);
        @(posedge clk_pix);repeat(4)@(posedge clk_pix);#1;
        if({vga_red,vga_green,vga_blue}!==wanted)
            $fatal(1,"Uploaded screen (%0d,%0d) got %h expected %h",x,y,{vga_red,vga_green,vga_blue},wanted);
    endtask
    task automatic select_menu(input byte slot);
        command_header('h21,0,1);
        upload_packet[6] = slot;
        send_command(1);
        wait(dut.menu_slot == slot[1:0]);
    endtask

    task automatic upload_test_map;
        logic[15:0] tile_crc;
        int count,offset;
        $readmemh("../../assets/maps/test_upload_v1.mem",upload_tiles);
        tile_crc=16'hffff;
        for(int i=0;i<4800;i++)tile_crc=crc_byte(tile_crc,upload_tiles[i]);
        command_header('h10,1,26);
        // Payload: map 0/revision 1, 80x60x8, zero checkpoints, (96,96), +X.
        upload_packet[6]=0;upload_packet[7]=1;upload_packet[8]=80;upload_packet[9]=60;
        upload_packet[10]=8;upload_packet[11]=0;
        upload_packet[12]=0;upload_packet[13]=96;upload_packet[14]=0;upload_packet[15]=96;
        upload_packet[16]=1;upload_packet[17]=0;
        upload_packet[20]=8'h12;upload_packet[21]=8'hc0;
        upload_packet[22]=tile_crc[15:8];upload_packet[23]=tile_crc[7:0];
        // Finish descriptor: axis X, +1, X=144, span Y=[64,128).
        upload_packet[24]=0;upload_packet[25]=1;upload_packet[26]=0;upload_packet[27]=144;
        upload_packet[28]=0;upload_packet[29]=64;upload_packet[30]=0;upload_packet[31]=128;
        send_command(26);wait_ack(1,'h10,0,1);
        if(!dut.uploaded_blank) $fatal(1,"BEGIN ACK before display blanked");
        repeat(8)@(posedge clk_pix);#1;
        if({vga_red,vga_green,vga_blue}!==0) $fatal(1,"Loading not black");
        for(int part=0;part<38;part++)begin
            offset=part*128;count=part==37?64:128;
            command_header('h11,part+2,count+3);
            upload_packet[6]=8'(offset>>8);upload_packet[7]=8'(offset);upload_packet[8]=8'(count);
            for(int i=0;i<count;i++)upload_packet[9+i]=upload_tiles[offset+i];
            send_command(count+3);wait_ack(part+2,'h11,offset+count,1);
        end
        command_header('h12,40,0);send_command(0);wait_ack(40,'h12,4800,2);
        wait(!dut.uploaded_blank&&dut.uploaded_mode);
        #1;
        if(dut.car_center_x!==96||dut.car_center_y!==96||dut.cos_q8!==256||dut.sin_q8!==0)
            $fatal(1,"Uploaded spawn not selected");
        displayed_pixel(0,0,12'hd33); // red wall
        displayed_pixel(8,8,12'h445); // asphalt
        displayed_pixel(72,64,12'hdb8); // gravel patch starts here
        displayed_pixel(144,100,12'h111); // new finish at X=144
        displayed_pixel(320,100,12'h445); // old finish at X=320 is gone
        displayed_pixel(544,240,12'h445); // old fixed checkpoint arch is gone
        command_header('h20,99,48);
        upload_packet[6]=2; upload_packet[8]=1; // RACING, map 0, running
        {upload_packet[10],upload_packet[11]}=16'd310;
        {upload_packet[12],upload_packet[13]}=16'd252;
        {upload_packet[14],upload_packet[15]}=16'd256;
        {upload_packet[18],upload_packet[19],upload_packet[20],upload_packet[21]}=32'd12345;
        upload_packet[32]=0; // finish, MCU computed a 1.250 s advantage
        {upload_packet[33],upload_packet[34],upload_packet[35],upload_packet[36]}=32'd1250;
        upload_packet[39]=1;
        {upload_packet[46],upload_packet[47]}=-16'sd256; // ghost facing up
        {upload_packet[40],upload_packet[41]}=16'd330;
        {upload_packet[42],upload_packet[43]}=16'd252;
        upload_packet[52]=1;
        upload_packet[38]=1;
        send_command(48); wait_ack(40,'h12,4800,2);
        wait(dut.time_active);
        #1;
        if(dut.lap_digits!==20'h01234 || dut.delta_digits!==20'h00125 ||
           !dut.split_ahead || !dut.split_visible || dut.i_RACE_SCENE.car_center_x!==310)
            $fatal(1,"DISPLAY_STATE time, split, or pose mismatch");
        displayed_pixel(16,2,12'h112); // first stroke of LAP
        displayed_pixel(16,18,12'h063); // finish delta ahead
        displayed_pixel(544,2,12'h112); // B of BEST, aligned with LAP
        displayed_pixel(544,18,12'h112); // L of LAST
        if ($signed(dut.ghost_sin)!==-256) $fatal(1,"ghost heading");
        displayed_pixel(330,252,12'h8ac); // stationary ghost center
        {upload_packet[10],upload_packet[11]}=16'd350;
        {upload_packet[40],upload_packet[41]}=16'd350;
        {upload_packet[44],upload_packet[45]}=16'd256;
        {upload_packet[46],upload_packet[47]}=0;
        send_command(48);
        wait(dut.ghost_cos==256);
        if(dut.ghost_x!==350 || dut.display_pose[41:31]!==350) $fatal(1,"moving ghost and player");
        displayed_pixel(350,252,12'h111); // player covers the ghost
        command_header('h13,41,0);send_command(0);wait_ack(41,'h13,0,0);
        wait(dut.uploaded_blank);
        repeat(8)@(posedge clk_pix);#1;
        if({vga_red,vga_green,vga_blue}!==0) $fatal(1,"Aborted map did not blank");
    endtask

    initial begin
        repeat (2) @(negedge clk_12m);
        reset_n = 1'b1;
        wait (dut.pll_locked);
        // First edge fills the reset synchronizer; second releases reset.
        @(negedge clk_pix);
        if (dut.reset_pix_n !== 1'b0) $fatal(1, "Reset released too early");
        @(negedge clk_pix);
        if (dut.reset_pix_n !== 1'b1) $fatal(1, "Reset did not release");
        repeat (8) @(negedge clk_pix); // Fill the scene and sync pipelines.

        repeat (800 * 525) begin
            @(posedge clk_pix);
            // Capture the pre-edge scene and syncs, before NBA updates.
            expected_rgb = dut.hud_opaque ? {dut.hud_rgb[23:20], dut.hud_rgb[15:12], dut.hud_rgb[7:4]} : {dut.rgb[23:20], dut.rgb[15:12], dut.rgb[7:4]};
            expected_hsync = dut.hsync_q[3];
            expected_vsync = dut.vsync_q[3];
            expected_visible = dut.i_RACE_SCENE.visible_q[3];
            if (!dut.hsync) hsync_pixels++;
            if (!dut.vsync) vsync_pixels++;
            if (dut.vblank_tick) ticks++;
            if (dut.visible) begin
                if (active_pixels == 0) begin
                    frame_x = dut.car_center_x;
                    frame_y = dut.car_center_y;
                end
                if (dut.car_center_x !== frame_x || dut.car_center_y !== frame_y)
                    $fatal(1, "Demo position changed during visible frame");
                active_pixels++;
            end
            #1ns;
            if ({vga_red, vga_green, vga_blue} !== expected_rgb ||
                vga_hsync !== expected_hsync || vga_vsync !== expected_vsync)
                $fatal(1, "VGA output pipeline mismatch");
            if (!expected_visible && {vga_red, vga_green, vga_blue} !== 12'd0)
                $fatal(1, "VGA blanking must be black");
        end
        if (active_pixels != 640 * 480 || hsync_pixels != 96 * 525 ||
            vsync_pixels != 2 * 800 || ticks != 1)
            $fatal(1, "Incorrect VGA frame counts");
        if (frame_x !== 100 || frame_y !== 96)
            $fatal(1, "Demo motion did not advance during blanking");

        displayed_pixel(256,228,12'h112); // first stroke of Digikart
        displayed_pixel(268,228,12'hfff); // inter-character space
        displayed_pixel(256,244,12'h112); // bottom stroke of D with the race HUD disabled
        // Move across all three choices before uploading any map.
        select_menu(1);
        displayed_pixel(182,234,12'hfc5); // selected card
        displayed_pixel(280,234,12'h234);
        displayed_pixel(120,64,12'h445);  // the demo asphalt still shows
        displayed_pixel(168,224,12'h274); // the grass around the cards still shows
        select_menu(2);
        displayed_pixel(182,234,12'h234);
        displayed_pixel(280,234,12'hfc5);
        select_menu(3);
        displayed_pixel(378,234,12'hfc5);
        select_menu(0);
        upload_test_map();
        // An uploaded map can be left for the selector without resetting.
        select_menu(2);
        displayed_pixel(280,234,12'hfc5);
        displayed_pixel(120,64,12'h445);
        if (dut.car_center_x !== dut.demo_x || dut.car_center_y !== dut.demo_y)
            $fatal(1, "Selector did not restore the autonomous demo car");
        frame_x = dut.car_center_x;
        frame_y = dut.car_center_y;
        wait (dut.vblank_tick);
        repeat (2) @(posedge clk_pix);
        if (dut.car_center_x === frame_x && dut.car_center_y === frame_y)
            $fatal(1, "Demo car stopped moving with the selector open");
        // Assert reset away from a clock edge and require immediate black.
        @(negedge clk_pix);
        #3ns;
        reset_n = 1'b0;
        #1ns;
        if ({vga_red, vga_green, vga_blue, vga_hsync, vga_vsync} !== 14'b11)
            $fatal(1, "Reset must drive black RGB and inactive syncs");
        if (dut.car_center_x !== 96 || dut.car_center_y !== 96)
            $fatal(1, "Reset did not restore demo pose");
        $display("PASS: animated infield selector, VGA timing, live pose, full MCU map upload, A7 ACKs, blanking, displayed tile/finish pixels, spawn and reset");
        $finish;
    end

    initial begin
        #400ms;
        $fatal(1, "VGA top test timed out");
    end
endmodule

// Behavioral model of the enabled internal oscillator, divided to 24 MHz.
module HSOSC #(parameter CLKHF_DIV = "0b01") (
    input CLKHFPU, CLKHFEN, output logic CLKHF = 0
);
    timeunit 1ns; timeprecision 1ps;
    always #20.833 CLKHF = CLKHFPU && CLKHFEN ? ~CLKHF : 1'b0;
endmodule
