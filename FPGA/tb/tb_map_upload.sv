// End-to-end wire tests: real A6 packet parsing, payload RAM, map writes,
// exact replay, A7 snapshots/CRC, full-map readback CRC, and reset recovery.
module tb_map_upload;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, reset_n = 0, spi_sck = 0, spi_mosi = 0, spi_cs_n = 1;
    logic vblank_tick = 0;
    wire spi_miso, pose_valid, packet_error, command_valid, command_reject, command_complete;
    wire signed [10:0] pose_x, pose_y;
    wire signed [9:0] pose_cos, pose_sin;
    wire [7:0] command_code, payload_address, payload_data, command_error;
    wire [7:0] map_state, last_map_cmd, map_id;
    wire [15:0] command_seq, command_length, command_crc, last_map_seq, next_offset, map_crc;
    wire map_ready;
    wire [719:0] map_metadata;
    logic [12:0] display_address = 0;
    wire [7:0] display_data;
    logic [7:0] message [0:159], reply [0:31];
    int writes = 0;
    logic was_ready = 0;
    always #20.833 clk = ~clk;
    always begin
        #50000; @(negedge clk); vblank_tick = 1;
        @(negedge clk); vblank_tick = 0;
    end
    spi_game_receiver transport (.clk(clk), .reset_n(reset_n), .spi_sck(spi_sck),
        .spi_mosi(spi_mosi), .spi_cs_n(spi_cs_n), .spi_miso(spi_miso),
        .pose_valid(pose_valid), .packet_error(packet_error), .pose_x(pose_x), .pose_y(pose_y),
        .pose_cos(pose_cos), .pose_sin(pose_sin), .command_valid(command_valid),
        .command_code(command_code), .command_seq(command_seq), .command_length(command_length),
        .command_crc(command_crc), .payload_address(payload_address), .payload_data(payload_data),
        .command_reject(command_reject), .command_complete(command_complete), .command_error(command_error),
        .map_state(map_state), .last_map_cmd(last_map_cmd), .map_error(8'd0), .map_id(map_id),
        .last_map_seq(last_map_seq), .next_offset(next_offset), .received_count(next_offset), .map_crc(map_crc));
    map_upload_controller backend (.*);
    always @(posedge clk) begin
        logic blank_at_edge;
        blank_at_edge = vblank_tick;
        if (backend.ram_write) writes++;
        #1;
        if (map_ready && !was_ready && !blank_at_edge) $fatal(1, "Map became ready outside vblank");
        was_ready = map_ready;
    end
    function automatic logic [7:0] tile(input int address);
        return 8'((address * 37) ^ (address >> 4));
    endfunction
    function automatic logic [15:0] crc_byte(input logic [15:0] crc, input logic [7:0] data);
        logic [15:0] c;
        c = crc;
        for (int i = 7; i >= 0; i--)
            c = c[15] ^ data[i] ? (c << 1) ^ 16'h1021 : c << 1;
        return c;
    endfunction
    task automatic build(input int cmd, seq, len);
        for (int i = 0; i < 160; i++) message[i] = 0;
        message[0]=8'ha6; message[1]=8'(cmd);
        message[2]=8'(seq >> 8); message[3]=8'(seq);
        message[4]=8'(len >> 8); message[5]=8'(len);
    endtask
    task automatic seal(input int len);
        logic [15:0] c;
        c = 16'hffff;
        for (int i = 0; i < 6+len; i++) c = crc_byte(c,message[i]);
        message[6+len]=c[15:8]; message[7+len]=c[7:0];
    endtask
    task automatic gate(input int payload_offset, axis, direction, position, lo, hi);
        int p;
        p = 6+payload_offset;
        message[p]=8'(axis); message[p+1]=8'(direction);
        message[p+2]=8'(position >> 8); message[p+3]=8'(position);
        message[p+4]=8'(lo >> 8); message[p+5]=8'(lo);
        message[p+6]=8'(hi >> 8); message[p+7]=8'(hi);
    endtask
    task automatic begin_map(input int seq, expected_crc, id = 7);
        build('h10,seq,50); // Three checkpoints: 26+3*8.
        message[6]=8'(id); message[7]=2; message[8]=80; message[9]=60;
        message[10]=8; message[11]=3;
        message[12]=0; message[13]=96; message[14]=0; message[15]=96;
        message[16]=1; message[17]=0; // +1.0 cosine; zero sine.
        message[20]=8'h12; message[21]=8'hc0;
        message[22]=8'(expected_crc >> 8); message[23]=8'(expected_crc);
        gate(18,0,1,320,48,144);
        gate(26,1,1,240,496,592);
        gate(34,0,-1,320,336,432);
        gate(42,1,-1,240,48,144);
        seal(50);
    endtask
    task automatic chunk(input int seq, offset, count);
        build('h11,seq,count+3);
        message[6]=8'(offset >> 8); message[7]=8'(offset); message[8]=8'(count);
        for (int i = 0; i < count; i++) message[9+i]=tile(offset+i);
        seal(count+3);
    endtask
    task automatic exchange(input logic [7:0] tx, output logic [7:0] rx);
        rx = 0;
        for (int b = 7; b >= 0; b--) begin
            spi_mosi=tx[b]; #200; spi_sck=1; #1;
            rx={rx[6:0],spi_miso}; #199; spi_sck=0;
        end
    endtask
    task automatic send(input int bytes);
        logic [7:0] unused;
        #73; spi_cs_n=0; #1000;
        for (int i = 0; i < bytes; i++) exchange(message[i],unused);
        #100; spi_cs_n=1; #1000;
    endtask
    task automatic status;
        logic [7:0] unused;
        logic [15:0] c;
        #73; spi_cs_n=0; #1000;
        exchange(8'ha7,unused);
        for (int i = 0; i < 32; i++) exchange(0,reply[i]);
        #100; spi_cs_n=1; #1000;
        c=16'hffff;
        for (int i = 0; i < 30; i++) c=crc_byte(c,reply[i]);
        if (reply[0] !== 8'h5a || reply[1] !== 1 || {reply[30],reply[31]} !== c)
            $fatal(1,"Bad A7 response");
    endtask
    task automatic ack(input int seq, cmd, offset, expected_state);
        bit found;
        found=0;
        for (int attempt=0; attempt<30; attempt++) begin
            status();
            if ({reply[4],reply[5]} == 16'(seq) && reply[3] == 8'(cmd) && reply[8] == 0) begin
                found=1; break;
            end
        end
        if (!found || {reply[6],reply[7]} !== 16'(offset) ||
            {reply[10],reply[11]} !== 16'(offset) || reply[2] !== 8'(expected_state))
            $fatal(1,"ACK wanted seq=%0d cmd=%h offset=%0d state=%0d; got seq=%0d cmd=%h off=%0d state=%0d err=%0d",
                seq,cmd,offset,expected_state,{reply[4],reply[5]},reply[3],{reply[6],reply[7]},reply[2],reply[8]);
    endtask
    task automatic error_status(input int error, seq, offset, expected_state);
        for (int attempt=0; attempt<30; attempt++) begin
            status();
            if (reply[8] == 8'(error)) break;
        end
        if (reply[8] !== 8'(error) || {reply[4],reply[5]} !== 16'(seq) ||
            {reply[6],reply[7]} !== 16'(offset) || reply[2] !== 8'(expected_state))
            $fatal(1,"Error wanted %0d, seq %0d off %0d state %0d; got err %0d seq %0d off %0d state %0d",
                error,seq,offset,expected_state,reply[8],{reply[4],reply[5]},{reply[6],reply[7]},reply[2]);
    endtask
    initial begin
        logic [15:0] expected_crc;
        int before_writes;
        expected_crc=16'hffff;
        for (int i=0; i<4800; i++) expected_crc=crc_byte(expected_crc,tile(i));
        #111; reset_n=1; #1000;
        status(); if (reply[2] !== 0 || map_ready) $fatal(1,"Reset status");
        build('h12,1,0); seal(0); send(8); error_status(9,0,0,0);
        begin_map(100,expected_crc); message[8]=40; seal(50); send(58); error_status(8,0,0,0);
        begin_map(100,expected_crc); message[31]=48; seal(50); send(58); error_status(8,0,0,0); // finish span empty
        begin_map(100,expected_crc); message[25]=0; seal(50); send(58); error_status(8,0,0,0); // direction zero

        begin_map(65534,expected_crc); send(58); ack(65534,'h10,0,1);
        if (map_metadata[719:712] !== 7 || map_metadata[711:704] !== 2 ||
            map_metadata[671:656] !== 96 || map_metadata[639:624] !== 256)
            $fatal(1,"Metadata layout");
        send(58); ack(65534,'h10,0,1); // lost BEGIN ACK retry

        chunk(65535,0,128); message[138]^=1; send(139); error_status(1,65534,0,1);
        chunk(65535,0,128); send(139); ack(65535,'h11,128,1);
        before_writes=writes;
        send(139); ack(65535,'h11,128,1);
        if (writes != before_writes) $fatal(1,"Duplicate chunk wrote twice");
        message[9]^=1; seal(131); send(139); error_status(4,65535,128,1);
        chunk(65535,0,128); send(139); ack(65535,'h11,128,1); // clear retry error
        chunk(2,128,128); send(139); error_status(4,65535,128,1);
        chunk(0,129,128); send(139); error_status(5,65535,128,1);
        chunk(0,128,128); send(139); ack(0,'h11,256,1); // u16 sequence wrap
        chunk(65535,0,128); send(139); error_status(4,0,256,1); // older replay
        build('h12,1,0); seal(0); send(8); error_status(8,0,256,1);
        for (int part=2; part<38; part++) begin
            chunk(part-1,part*128,part==37 ? 64 : 128);
            send(part==37 ? 75 : 139); ack(part-1,'h11,part==37 ? 4800 : (part+1)*128,1);
        end
        if (writes != 4800 || map_ready || map_crc !== expected_crc) $fatal(1,"Full upload accounting");
        send(75); ack(36,'h11,4800,1);
        if (writes != 4800) $fatal(1,"Final chunk retry duplicated writes");
        chunk(37,4800,1); send(12); error_status(8,36,4800,1);
        if (writes != 4800) $fatal(1,"Out-of-bounds chunk wrote RAM");
        build('h12,37,0); seal(0); send(8); ack(37,'h12,4800,2);
        if (!map_ready || {reply[12],reply[13]} !== expected_crc) $fatal(1,"Commit CRC/ready");
        send(8); ack(37,'h12,4800,2); // idempotent COMMIT
        for (int i=0; i<4800; i++) begin
            @(negedge clk); display_address=13'(i);
            @(posedge clk); #1;
            if (display_data !== tile(i)) $fatal(1,"RAM byte %0d mismatch",i);
        end
        begin_map(100,expected_crc); message[24]=2; seal(50); send(58);
        error_status(8,37,4800,2); // invalid replacement leaves committed metadata/map
        if (!map_ready || map_id != 7) $fatal(1,"Invalid BEGIN replaced map");
        chunk(38,0,1); send(12); error_status(9,37,4800,2);
        build('h13,38,0); seal(0); send(8); ack(38,'h13,0,0);
        send(8); ack(38,'h13,0,0); // idempotent ABORT

        // Load again, corrupt one physical RAM byte, and require readback CRC
        // failure even though every SPI packet and the write-stream CRC passed.
        begin_map(400,expected_crc,9); send(58); ack(400,'h10,0,1);
        for (int part=0; part<38; part++) begin
            chunk(401+part,part*128,part==37 ? 64 : 128);
            send(part==37 ? 75 : 139); ack(401+part,'h11,part==37 ? 4800 : (part+1)*128,1);
        end
        // Inject a bad write through the RAM port, independent of its internal model.
        @(negedge clk);
        force backend.i_TILES.write_enable = 1'b1;
        force backend.i_TILES.write_address = 13'd123;
        force backend.i_TILES.write_data = 8'h00; // Normally tile(123) = C0.
        @(negedge clk);
        release backend.i_TILES.write_data;
        release backend.i_TILES.write_address;
        release backend.i_TILES.write_enable;
        build('h12,439,0); seal(0); send(8);
        #500000; error_status(7,438,4800,3);
        if (map_ready) $fatal(1,"Corrupt RAM became READY");
        begin_map(500,expected_crc); send(58); ack(500,'h10,0,1);
        chunk(501,0,8); send(19); ack(501,'h11,8,1);
        reset_n=0; #100; reset_n=1; #1000;
        status(); if (reply[2] !== 0 || map_ready || next_offset != 0) $fatal(1,"Partial map survived reset as valid");
        build('h12,0,0); seal(0); send(8); error_status(9,0,0,0);
        build('h13,77,0); seal(0); send(8); ack(77,'h13,0,0);
        build('h20,123,48); seal(48); send(56); error_status(3,77,0,0);
        // Maximum/minimum gate-count boundaries, without another tile upload.
        begin_map(1000,expected_crc); message[5]=90; message[11]=8;
        for (int g=1; g<=8; g++) gate(18+g*8,1,1,32+16*g,16,624);
        seal(90); send(98); ack(1000,'h10,0,1);
        if (map_metadata[63:0] !== {8'd1,8'd1,16'd160,16'd16,16'd624})
            $fatal(1,"Eighth checkpoint descriptor");
        // A late invalid gate must not partially replace accepted metadata.
        begin_map(1001,expected_crc); message[5]=90; message[11]=8;
        for (int g=1; g<=8; g++) gate(18+g*8,0,-1,639,0,480);
        gate(82,0,-1,640,0,480);
        seal(90); send(98); error_status(8,1000,0,1);
        if (map_metadata[63:0] !== {8'd1,8'd1,16'd160,16'd16,16'd624})
            $fatal(1,"Invalid last checkpoint changed accepted metadata");
        gate(82,0,-1,639,0,480);
        seal(90); send(98); ack(1001,'h10,0,1);
        if (map_metadata[63:0] !== {8'd0,8'hff,16'd639,16'd0,16'd480})
            $fatal(1,"Packed checkpoint direction or coordinate expansion");
        begin_map(2000,expected_crc); message[5]=26; message[11]=0;
        seal(26); send(34); ack(2000,'h10,0,1);
        if (map_metadata[679:672] !== 0 || map_metadata[511:0] !== 0)
            $fatal(1,"Zero-checkpoint metadata retained stale gates");
        $display("PASS: 4800-byte wire uploads, exact RAM readback, metadata, retries, sequences/wrap, A7 ACKs/errors, CRC fault detection, vblank commit and reset");
        $finish;
    end
    initial begin #150ms; $fatal(1,"Map upload timeout"); end
endmodule
