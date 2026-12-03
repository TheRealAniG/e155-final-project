module tb_race_time_state;
    timeunit 1ns; timeprecision 1ps;
    logic clk=0, reset_n=0, map_ready=1, start=0, vblank_tick=0;
    logic [7:0] map_id=0, payload_data;
    wire reading, active, ahead, split_visible;
    wire [7:0] payload_address;
    wire [41:0] pose;
    wire [19:0] lap_digits, delta_digits;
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
        repeat (90) @(negedge clk); // finish the formatter during vertical blank
    endtask
    initial begin
        foreach(payload[i]) payload[i]=0;
        repeat(2) @(negedge clk); reset_n=1;
        send(2,0,1,4432,4432,1);
        if(active!==0) $fatal(1,"mid-frame publication");
        frame();
        if(!active || !ahead || !split_visible || split_gate!=1 ||
           lap_digits!==20'h00443 || delta_digits!==20'h00056) $fatal(1,"CP1 ahead");
        repeat(170) frame();
        send(2,0,1,9521,4432,1); frame();
        if(split_visible || lap_digits!==20'h00952) $fatal(1,"duplicate renewed popup");
        send(2,0,2,10800,10750,2);
        if(split_visible) $fatal(1,"mid-frame split");
        frame();
        if(!split_visible || ahead || delta_digits!==20'h00075) $fatal(1,"CP2 behind");
        send(2,0,3,15000,15000,3); frame();
        if(ahead || !split_visible || delta_digits!==0) $fatal(1,"CP3 on pace");
        send(2,0,255,0,-1,0); frame();
        if(split_visible || lap_digits!==0) $fatal(1,"race reset");
        send(2,0,1,32'hffffffff,32'hfffffffe,1); frame();
        if(lap_digits!==20'h99999 || delta_digits!==20'h99999) $fatal(1,"time saturation");
        send(0,0,255,0,-1,0); frame();
        if(active || split_visible) $fatal(1,"home did not clear");
        send(2,1,1,100,100,1); frame();
        if(active) $fatal(1,"wrong map");
        $display("PASS: fixed checkpoint deltas, BCD, frame latch, popup expiry, reset, saturation and map ID");
        $finish;
    end
endmodule
