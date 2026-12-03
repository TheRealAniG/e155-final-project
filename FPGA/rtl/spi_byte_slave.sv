// Oversampled mode-0, MSB-first slave. All registers use the pixel clock.
// At 24 MHz: SCK <= 2.5 MHz, CS setup/high >= 1 us. MOSI changes on falling
// SCK; MISO changes after synchronized falling SCK, ahead of the next rise.
// tx_byte must provide the NEXT byte by the falling edge ending the old byte.
module spi_byte_slave (
    input logic clk, reset_n, spi_sck, spi_mosi, spi_cs_n,
    input logic [7:0] tx_byte,
    output wire spi_miso,
    output logic transaction_start, transaction_end, partial_byte,
    output logic byte_valid,
    output logic [7:0] rx_byte
);
    (* ASYNC_REG = "TRUE", syn_preserve = 1 *) logic [1:0] sck_sync, cs_sync, mosi_sync;
    logic sck_last, cs_last;
    logic [2:0] bit_count;
    logic [7:0] rx_shift, tx_shift;
    wire sck_rise = sck_sync[1] && !sck_last;
    wire sck_fall = !sck_sync[1] && sck_last;
    wire cs_fall = !cs_sync[1] && cs_last;
    wire cs_rise = cs_sync[1] && !cs_last;
    // Deselect immediately at the physical pin, including during reset.
    assign spi_miso = !spi_cs_n && reset_n ? tx_shift[7] : 1'bz;

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            sck_sync <= 0; cs_sync <= '1; mosi_sync <= 0;
            sck_last <= 0; cs_last <= 1;
            bit_count <= 0; rx_shift <= 0; tx_shift <= 0; rx_byte <= 0;
            transaction_start <= 0; transaction_end <= 0; partial_byte <= 0; byte_valid <= 0;
        end else begin
            sck_sync <= {sck_sync[0], spi_sck};
            cs_sync <= {cs_sync[0], spi_cs_n};
            mosi_sync <= {mosi_sync[0], spi_mosi};
            sck_last <= sck_sync[1]; cs_last <= cs_sync[1];
            transaction_start <= 0; transaction_end <= 0; byte_valid <= 0;
            if (cs_fall) begin
                transaction_start <= 1; bit_count <= 0;
                rx_shift <= 0; tx_shift <= 0; partial_byte <= 0;
            end else if (cs_rise) begin
                transaction_end <= 1;
                partial_byte <= bit_count != 0;
                bit_count <= 0; tx_shift <= 0;
            end else if (!cs_sync[1]) begin
                if (sck_rise) begin
                    rx_shift <= {rx_shift[6:0], mosi_sync[1]};
                    bit_count <= bit_count + 1'b1;
                    if (bit_count == 7) begin
                        rx_byte <= {rx_shift[6:0], mosi_sync[1]};
                        byte_valid <= 1;
                    end
                end
                if (sck_fall)
                    tx_shift <= bit_count == 0 ? tx_byte : {tx_shift[6:0], 1'b0};
            end
        end
    end
endmodule
