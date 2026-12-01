module tb_spi_transport;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, reset_n = 0, spi_sck = 0, spi_mosi = 0, spi_cs_n = 1;
    wire spi_miso;
    wire pose_valid, packet_error, command_valid;
    wire signed [10:0] pose_x, pose_y;
    wire signed [9:0] pose_cos, pose_sin;
    wire [7:0] command_code, payload_data;
    wire [15:0] command_seq, command_length, command_crc;
    logic command_complete = 0;
    logic [7:0] payload_address = 0;
    logic reject_commands = 0;
    wire command_reject = command_valid && reject_commands;
    logic [7:0] command_error = 3;
    logic [7:0] map_state = 1, last_map_cmd = 8'h11, map_error = 0, map_id = 7;
    logic [15:0] last_map_seq = 16'h0123, next_offset = 128, received_count = 128, map_crc = 16'hbeef;
    logic [7:0] message [0:159], reply [0:31];
    int commands = 0, poses = 0;
    realtime half_period = 200.0;
    always #20.833 clk = ~clk;
    spi_game_receiver dut (.*);
    always @(negedge clk) begin
        if (command_valid) commands++;
        if (pose_valid) poses++;
    end
    function automatic logic [15:0] crc_byte(input logic [15:0] crc, input logic [7:0] data);
        logic [15:0] c;
        c = crc;
        // Independent bit-serial reference, rather than the DUT byte expression.
        for (int i = 7; i >= 0; i--) begin
            if (c[15] ^ data[i]) c = (c << 1) ^ 16'h1021;
            else c = c << 1;
        end
        return c;
    endfunction
    task automatic build(input logic [7:0] cmd, input int seq, len, version = 1);
        for (int i = 0; i < 160; i++) message[i] = 0;
        message[0] = 8'ha6; message[1] = 8'(version); message[2] = cmd;
        message[3] = 8'(seq >> 8); message[4] = 8'(seq);
        message[5] = 8'(len >> 8); message[6] = 8'(len);
    endtask
    task automatic seal(input int len);
        logic [15:0] c;
        c = 16'hffff;
        for (int i = 0; i < 7 + len; i++) c = crc_byte(c, message[i]);
        message[7+len] = c[15:8]; message[8+len] = c[7:0];
    endtask
    task automatic begin_transfer;
        #73; spi_cs_n = 0; #1000;
    endtask
    task automatic end_transfer;
        #50; spi_cs_n = 1; #1;
        if (spi_miso !== 1'bz) $fatal(1, "MISO not released on CS high");
        #1000;
    endtask
    task automatic exchange(input logic [7:0] tx, output logic [7:0] rx);
        logic sampled;
        rx = 0;
        for (int b = 7; b >= 0; b--) begin
            spi_mosi = tx[b];
            #(half_period); spi_sck = 1;
            #1; sampled = spi_miso; rx = {rx[6:0], sampled};
            #(half_period-2);
            if (spi_miso !== sampled) $fatal(1, "MISO changed during SCK high");
            #1; spi_sck = 0;
        end
    endtask
    task automatic send(input int bytes, partial_bits = 0);
        logic [7:0] unused;
        begin_transfer();
        for (int i = 0; i < bytes; i++) exchange(message[i], unused);
        for (int i = 0; i < partial_bits; i++) begin
            spi_mosi = 1; #(half_period); spi_sck = 1;
            #(half_period); spi_sck = 0;
        end
        end_transfer();
    endtask
    task automatic status(input bit mutate = 0, input bit gap = 0);
        logic [7:0] unused;
        logic [15:0] c;
        begin_transfer();
        exchange(8'ha7, unused);
        if (gap) #1000;
        if (mutate) begin
            // Snapshot must retain the pre-CS values during this reply.
            map_state = 2; next_offset = 4800; received_count = 4800; map_id = 9;
        end
        for (int i = 0; i < 32; i++) exchange(0, reply[i]);
        end_transfer();
        if (reply[0] !== 8'h5a || reply[1] !== 1) $fatal(1, "A7 byte alignment/version");
        for (int i = 14; i < 30; i++)
            if (reply[i] !== 0) $fatal(1, "Nonzero reserved status byte %0d", i);
        c = 16'hffff;
        for (int i = 0; i < 30; i++) c = crc_byte(c, reply[i]);
        if ({reply[30], reply[31]} !== c) $fatal(1, "A7 CRC mismatch");
    endtask
    task automatic expect_error(input int code);
        status();
        if (reply[8] !== 8'(code)) $fatal(1, "Status error got %0d expected %0d", reply[8], code);
        if ({reply[4],reply[5]} !== 16'h0123)
            $fatal(1, "Transport modified backend map ACK");
    endtask
    task automatic expect_payload(input int address, value);
        @(negedge clk); payload_address = 8'(address);
        @(posedge clk); #1;
        if (payload_data !== 8'(value)) $fatal(1, "Payload[%0d] got %h expected %h", address, payload_data, value);
    endtask
    initial begin
        logic [15:0] check_crc;
        int old_count;
        #111; reset_n = 1; #1000;
        check_crc = 16'hffff;
        for (int ch = 49; ch <= 57; ch++) check_crc = crc_byte(check_crc, 8'(ch));
        if (check_crc != 16'h29b1) $fatal(1, "CRC reference sanity vector");
        status(1,0);
        if (reply[2] !== 1 || reply[9] !== 7 || {reply[6],reply[7]} !== 128 ||
            {reply[10],reply[11]} !== 128 || {reply[12],reply[13]} !== 16'hbeef)
            $fatal(1, "Status snapshot incoherent");
        status(0,1);
        if (reply[2] !== 2 || reply[9] !== 9 || {reply[6],reply[7]} !== 4800)
            $fatal(1, "Next poll did not refresh status");

        // Frozen COMMIT regression vector A6 01 12 00 02 00 00 FE FD.
        build(8'h12,2,0); seal(0);
        if ({message[7],message[8]} !== 16'hfefd) $fatal(1, "Commit regression vector");
        send(9);
        if (commands != 1 || command_seq != 2 || command_code != 8'h12 || command_length != 0)
            $fatal(1, "Valid commit transport event");
        expect_error(0);

        build(8'h11,2,131); message[9] = 128; seal(131);
        if ({message[138],message[139]} !== 16'hdbee) $fatal(1, "Chunk regression vector");
        send(140);
        if (commands != 2) $fatal(1, "Max chunk rejected");
        expect_payload(0,0); expect_payload(1,0); expect_payload(2,128); expect_payload(130,0);
        // Test every payload byte; no stale tail, including high-bit values.
        build(8'h11,3,131);
        for (int i = 0; i < 131; i++) message[7+i] = 8'(i ^ 8'hd3);
        message[9] = 128; seal(131); send(140);
        if (commands != 3) $fatal(1, "Pattern chunk rejected");
        for (int i = 0; i < 131; i++) expect_payload(i, i == 2 ? 128 : i ^ 8'hd3);
        // A7 must not overwrite command payload.
        status(); expect_payload(130,130 ^ 8'hd3);
        build(8'h10,4,90); message[12] = 8; seal(90); send(99);
        build(8'h20,5,48); seal(48); send(57);
        if (commands != 5) $fatal(1, "Begin/display transport validation");

        // Version-value rejection intentionally disabled; byte still has CRC
        // coverage and occupies the same header position as before.
        build(8'h12,6,0,2); seal(0); send(9); expect_error(0);
        if (commands != 6) $fatal(1, "Version byte should be ignored");
        old_count = commands;
        build(8'h12,6,0); seal(0); message[8] ^= 1; send(9); expect_error(1);
        build(8'h99,6,0); seal(0); send(9); expect_error(3);
        build(8'h12,6,1); seal(1); send(10); expect_error(6);
        build(8'h20,6,47); seal(47); send(56); expect_error(6);
        build(8'h11,6,4); message[9] = 0; seal(4); send(13); expect_error(6);
        build(8'h11,6,4); message[9] = 2; seal(4); send(13); expect_error(6);
        build(8'h10,6,26); message[12] = 1; seal(26); send(35); expect_error(6);
        build(8'h11,6,132); seal(132); send(141); expect_error(6);
        build(8'h11,6,131); message[9] = 128; seal(131);
        send(139); expect_error(10);
        send(140,1); expect_error(10);
        send(141); expect_error(6);
        build(8'h12,6,0); seal(0); send(3); expect_error(10);
        if (commands != old_count) $fatal(1, "Invalid command escaped validation");

        // Until a controller exists, its rejection must not synthesize a map ACK.
        reject_commands = 1;
        build(8'h12,7,0); seal(0); send(9); expect_error(3);
        reject_commands = 0;
        // Valid A5 fixed vector must still decode amid A6/A7 traffic.
        message[0]=8'ha5; message[1]=0; message[2]=8'h60; message[3]=0; message[4]=8'h60;
        message[5]=1; message[6]=0; message[7]=0; message[8]=0; message[9]=8'ha4;
        send(10);
        if (poses != 1 || pose_x != 96 || pose_y != 96 || pose_cos != 256 || pose_sin != 0)
            $fatal(1, "Legacy A5 regression");

        // Poll at another non-integer phase/rate; test deselect mid-byte recovery.
        half_period = 237.1; status();
        message[0] = 8'ha7; send(1,3); expect_error(10);
        begin_transfer();
        #200; spi_sck = 1; #200; spi_sck = 0;
        reset_n = 0; #100; spi_cs_n = 1; #100; reset_n = 1; #1000;
        status();
        if (reply[8] !== 0) $fatal(1, "Reset did not clear transport error");
        $display("PASS: A5/A6/A7, frozen CRC vectors, all payload bytes, status alignment/snapshot/CRC, malformed transactions and reset");
        $finish;
    end
    initial begin #20ms; $fatal(1, "Transport test timeout"); end
endmodule
