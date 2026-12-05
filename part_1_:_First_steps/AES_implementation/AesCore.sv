`timescale 1ns / 1ps

// This module implements the classic operations of an AES block encryption

module aescore(
    input logic                   CLK,
    input logic                   RST,
    input logic [0:10][0:15][7:0] K,
    input logic [0:15][7:0]       BLOCK_IN,
    input logic                   START,
    input logic [0:15][7:0]       SBOX_DATA,
    output logic [0:15][7:0]      BLOCK_OUT,
    output logic                  READY,
    output logic [0:15][7:0]      SBOX_ADDR
);

    typedef enum logic [2:0] {
        WAIT_KEY,
        IDLE,
        ARK,
        SUB,
        SHIFT,
        MIX,
        OUT,
        RDY
    } state_t;

    localparam NROUNDS = 4'd10;

    logic [0:15][7:0] blk;
    logic [3:0]       round;
    state_t           state;

    function automatic logic [7:0] xtime(input logic [7:0] b);
        return {b[6:0], 1'b0} ^ {b[7] ? 8'h1B : 8'h00};
    endfunction

    function automatic logic [0:3][7:0] mix_columns (input logic [0:3][7:0] a);
        logic [7:0] t;
        logic [0:3][7:0] r;
        t = a[0] ^ a[1] ^ a[2] ^ a[3];
        r[0] = a[0] ^ t ^ xtime(a[0] ^ a[1]);
        r[1] = a[1] ^ t ^ xtime(a[1] ^ a[2]);
        r[2] = a[2] ^ t ^ xtime(a[2] ^ a[3]);
        r[3] = a[3] ^ t ^ xtime(a[3] ^ a[0]);
        return r;
    endfunction 

    assign SBOX_ADDR = blk;

    always_ff @(posedge CLK) begin
        if (RST) begin
            blk <= '0;
            round <= 4'd0;
            BLOCK_OUT <= '0;
            READY <= 1'b0;
            state <= IDLE;   
        end else begin
            READY <= 1'b0;   // READY is a single-cycle pulse

            case (state)
                IDLE: begin
                    if (START) begin
                        blk <= BLOCK_IN;
                        round <= 4'd0;
                        state <= ARK;
                    end
                end

                ARK: begin
                    blk <= blk ^ K[round];
                    if (round == NROUNDS)
                        state <= OUT;
                    else begin
                        round <= round + 4'd1;
                        state <= SUB;
                    end
                end

                SUB: begin
                    blk <= SBOX_DATA;
                    state <= SHIFT;
                end

                SHIFT: begin
                    blk[0]  <= blk[0];
                    blk[1]  <= blk[5];
                    blk[2]  <= blk[10];
                    blk[3]  <= blk[15];
                    blk[4]  <= blk[4];
                    blk[5]  <= blk[9];
                    blk[6]  <= blk[14];
                    blk[7]  <= blk[3];
                    blk[8]  <= blk[8];
                    blk[9]  <= blk[13];
                    blk[10] <= blk[2];
                    blk[11] <= blk[7];
                    blk[12] <= blk[12];
                    blk[13] <= blk[1];
                    blk[14] <= blk[6];
                    blk[15] <= blk[11];
                    if (round == NROUNDS)
                        state <= ARK;
                    else
                        state <= MIX;
                end

                MIX: begin
                    blk[0:3] <= mix_columns(blk[0:3]);
                    blk[4:7] <= mix_columns(blk[4:7]);
                    blk[8:11] <= mix_columns(blk[8:11]);
                    blk[12:15] <= mix_columns(blk[12:15]);
                    state <= ARK;
                end  

                OUT: begin
                    BLOCK_OUT <= blk;
                    state <= RDY;
                end

                RDY: begin
                    READY <= 1'b1;
                    state <= IDLE;
                end       

                default: state <= IDLE;                       
            endcase
        end
    end
endmodule
