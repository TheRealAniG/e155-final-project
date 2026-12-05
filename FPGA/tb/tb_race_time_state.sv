module tb_race_time_state;
    timeunit 1ns; timeprecision 1ps;
    logic clk=0, reset_n=0, map_ready=1, start=0, vblank_tick=0;
    logic [7:0] map_id=0, payload_data;
    wire reading, active, ahead, split_visible;
    wire [7:0] payload_address;
    wire [41:0] pose;
    wire [19:0] lap_digits, delta_digits, record_digits;
    logic [2:0] record_row=0;
    wire [3:0] split_gate;
    logic [7:0] payload[0:47];
    always #5 clk=~clk;
    always_ff @(posedge clk) payload_data <= payload[payload_address];
    race_time_state dut(.*);
    task automatic send(input byte mode, id, gate, input int elapsed, split_ms, seq);
        payload[0]=mode; payload[1]=id; payload[26]=gate;
        {payload[12],payload[13],payload[14],payload[15]}=elapsed;
        {payload[27],payload[28],payload[29],payload[30]}=split_ms;
        {payload[31],payload[32]}=16'(seq);
        @(negedge clk); start=1;
        @(negedge clk); start=0;
        repeat(90) @(negedge clk);
    endtask
    task automatic frame;
        @(negedge clk); vblank_tick=1;
        @(negedge clk); vblank_tick=0;
        repeat (1600) @(negedge clk); // finish the formatter during vertical blank
    endtask
    initial begin
        foreach(payload[i]) payload[i]=0;
        repeat(2) @(negedge clk); reset_n=1;
        payload[46]=1;
        {payload[18],payload[19],payload[20],payload[21]}=32'd11234;
        {payload[22],payload[23],payload[24],payload[25]}=32'd10123;
        {payload[34],payload[35],payload[36],payload[37]}=32'd9876;
        {payload[38],payload[39],payload[40],payload[41]}=32'd10123;
        {payload[42],payload[43],payload[44],payload[45]}=32'hffffffff;
        // MCU rolling-start packet: parked at spawn, timer stopped, no split.
        payload[5]=96; payload[7]=128; payload[8]=1;
        send(2,0,255,0,-1,0);
        if(active!==0) $fatal(1,"mid-frame publication");
        frame();
        if (!active || pose[41:31]!==96 || pose[30:20]!==128 ||
            lap_digits!==0 || split_visible) $fatal(1,"parked HUD missing");
        send(2,0,1,4432,568,1);
        frame();
        if(!active || !ahead || !split_visible || split_gate!=1 ||
           lap_digits!==20'h00443 || delta_digits!==20'h00056) $fatal(1,"CP1 ahead");
        if(record_digits!==20'h01123) $fatal(1,"last lap");
        record_row=1; #1; if(record_digits!==20'h01012) $fatal(1,"race best");
        record_row=2; #1; if(record_digits!==20'h00987) $fatal(1,"map first");
        record_row=3; #1; if(record_digits!==20'h01012) $fatal(1,"map second");
        record_row=4; #1; if(record_digits!==20'hfffff) $fatal(1,"map third missing");
        repeat(175) frame();
        if(!split_visible) $fatal(1,"split expired");
        payload[46]=0;
        send(2,0,2,10800,750,2); frame();
        if(!split_visible || ahead || delta_digits!==20'h00075) $fatal(1,"CP2 behind");
        send(2,0,3,15000,-1,3); frame();
        if(!split_visible || split_gate!=3 || delta_digits!==20'hfffff) $fatal(1,"no reference");
        send(2,0,255,0,-1,0); frame();
        if(split_visible || lap_digits!==0) $fatal(1,"race reset");
        send(0,0,255,0,-1,0); frame();
        if(active || split_visible) $fatal(1,"home did not clear");
        $display("PASS: rolling start display, persistent splits, race and map times");
        $finish;
    end
endmodule
