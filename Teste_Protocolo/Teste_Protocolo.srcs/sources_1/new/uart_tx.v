`timescale 1ns / 1ps

// ============================================================
// UART Transmitter
//
// This module converts parallel data (8-bit) into a serial
// UART frame:
//
//   IDLE (tx=1)
//   START bit (tx=0)
//   8 DATA bits (LSB first)
//   optional PARITY bit
//   STOP bit (tx=1)
//
// Each bit is held for exactly one bit-time, driven by
// oversample_tick (acting as the baud timing enable).
// ============================================================

module uart_tx #(
    parameter DATA_BITS = 8
)(
    input wire       clk,              // System clock
    input wire       reset,            // Asynchronous reset
    input wire       oversample_tick,   // Timing tick (one bit-time)
    
    // Input handshake interface
    input wire       in_valid,          // Input data is valid
    output reg       in_ready,          // UART ready to accept data
    input wire [7:0] in_data,           // Byte to transmit
    
    // Parity configuration
    input wire       parity_en,          // Enable parity bit
    input wire       parity_odd,         // 1 = odd parity, 0 = even parity
    
    // UART output
    output reg       tx,                // Serial transmit line
    output reg       busy               // UART is transmitting
);

    // ========================================================
    // Internal registers
    // ========================================================

    reg [2:0] state;        // FSM state
    reg [3:0] bit_idx;      // Counts transmitted data bits (0-7)
    reg [7:0] shifter;      // Shift register holding transmit data
    reg       parity_bit;   // Precomputed parity bit

    // ========================================================
    // FSM state encoding
    // ========================================================

    localparam IDLE   = 0,  // Line idle, waiting for data
               START  = 1,  // Start bit
               DATA   = 2,  // Data bits
               PARITY = 3,  // Parity bit
               STOP   = 4;  // Stop bit

    // ========================================================
    // Main FSM
    // ========================================================
    // This FSM advances ONLY on oversample_tick, meaning:
    // - Each state transition corresponds to one UART bit-time
    // - tx only changes at valid UART bit boundaries
    // ========================================================

    always @(posedge clk or posedge reset)
    begin
        if (reset)
        begin
            // Reset UART to idle condition
            state    <= IDLE;
            tx       <= 1'b1;   // UART idle line is HIGH
            busy     <= 1'b0;
            in_ready <= 1'b1;   // Ready to accept new data
            bit_idx  <= 0;
        end
        else begin
            // Only advance UART logic on timing tick
            if (oversample_tick)
            begin
                case (state)

                    // ========================================
                    // IDLE: waiting for a new byte
                    // ========================================
                    IDLE:
                    begin
                        tx       <= 1'b1;   // Keep line idle
                        busy     <= 1'b0;
                        in_ready <= 1'b1;

                        // Handshake: accept data when valid
                        if (in_valid) begin
                            shifter    <= in_data;                 // Latch data
                            parity_bit <= ^in_data ^ parity_odd;   // Compute parity
                            state      <= START;                   // Begin frame
                            busy       <= 1'b1;
                            in_ready   <= 1'b0;
                        end
                    end

                    // ========================================
                    // START: transmit start bit (0)
                    // ========================================
                    START:
                    begin
                        tx      <= 1'b0;   // Start bit is LOW
                        state   <= DATA;   // Next: data bits
                        bit_idx <= 0;
                    end

                    // ========================================
                    // DATA: transmit 8 data bits (LSB first)
                    // ========================================
                    DATA:
                    begin
                        tx <= shifter[0];                    // Output LSB
                        shifter <= {1'b0, shifter[7:1]};     // Shift right

                        // If last data bit was sent
                        if (bit_idx == 7) begin
                            if (parity_en)
                                state <= PARITY;             // Go to parity bit
                            else
                                state <= STOP;               // Skip parity
                        end

                        bit_idx <= bit_idx + 1;
                    end

                    // ========================================
                    // PARITY: transmit parity bit
                    // ========================================
                    PARITY:
                    begin
                        tx    <= parity_bit;
                        state <= STOP;
                    end

                    // ========================================
                    // STOP: transmit stop bit (1)
                    // ========================================
                    STOP:
                    begin
                        tx    <= 1'b1;   // Stop bit is HIGH
                        state <= IDLE;   // Frame complete
                    end

                endcase
            end
        end
    end

endmodule
