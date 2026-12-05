`timescale 1ns / 1ps

module aesmode(
    input logic              CLK,
    input logic              RST,
    input logic              START,
    input logic              KEY_DONE,
    input logic [4:0]        RX_COUNT,
    input logic              RX_FULL,
    input logic [0:15][7:0]  RX_BLOCK,
    input logic              RX_BLOCK_READY,
    input logic              RX_CLEARED,
    input logic [0:15][7:0]  AES_BLOCK_IN,
    input logic              AES_READY,
    input logic              TX_READY,
    input logic              TX_DONE,
    output logic             BUSY,
    output logic             RX_PAUSED,
    output logic             RX_FETCH,
    output logic             RX_CLEAR,
    output logic [0:15][7:0] AES_BLOCK_OUT,
    output logic             AES_START,
    output logic [0:15][7:0] TX_BLOCK,
    output logic             TX_PUSH,
    output logic             TX_SEND
);

    typedef enum logic [3:0] {
        WAIT_KEY,
        IDLE,
        RX_GO,
        RX_WAIT,
        AES_DRIVE,
        AES_GO,
        AES_WAIT,
        TX_DRIVE,
        TX_GO,
        TX_WAIT,
        TX_FLUSH,
        TX_FLUSH_WAIT,
        RX_CLR,
        RX_CLR_WAIT
    } state_t;

    state_t state;
    logic [4:0] n_blocks;   
    logic [4:0] blk_cnt;    

    assign RX_PAUSED = (state != IDLE);
    assign BUSY = (state != IDLE) && (state != WAIT_KEY);

    always_ff @(posedge CLK) begin
        if (RST) begin
            state <= WAIT_KEY;
            n_blocks <= 5'd0;
            blk_cnt <= 5'd0;
            RX_FETCH <= 1'b0;
            RX_CLEAR <= 1'b0;
            AES_BLOCK_OUT <= '0;
            AES_START <= 1'b0;
            TX_BLOCK <= '0;
            TX_PUSH <= 1'b0;
            TX_SEND <= 1'b0;
        end else begin
            // single-cycle pulses
            RX_FETCH <= 1'b0;
            RX_CLEAR <= 1'b0;
            AES_START <= 1'b0;
            TX_PUSH <= 1'b0;
            TX_SEND <= 1'b0;

            case (state)
                WAIT_KEY: begin
                    if (KEY_DONE)
                        state <= IDLE;
                end

                IDLE: begin
                    if ((START || RX_FULL) && RX_COUNT != 5'd0) begin
                        n_blocks <= RX_COUNT;
                        blk_cnt <= 5'd0;
                        state <= RX_GO;
                    end
                end

                RX_GO: begin
                    RX_FETCH <= 1'b1;
                    state <= RX_WAIT;
                end

                RX_WAIT: begin
                    if (RX_BLOCK_READY)
                        state <= AES_DRIVE;
                end

                AES_DRIVE: begin
                    AES_BLOCK_OUT <= RX_BLOCK;
                    state <= AES_GO;
                end

                AES_GO: begin
                    AES_START <= 1'b1;
                    state <= AES_WAIT;
                end

                AES_WAIT: begin
                    if (AES_READY)
                        state <= TX_DRIVE;
                end

                TX_DRIVE: begin
                    TX_BLOCK <= AES_BLOCK_IN;
                    state <= TX_GO;
                end

                TX_GO: begin
                    TX_PUSH <= 1'b1;
                    state <= TX_WAIT;
                end

                TX_WAIT: begin
                    if (TX_READY) begin
                        blk_cnt <= blk_cnt + 5'd1;
                        if (blk_cnt + 5'd1 == n_blocks)
                            state <= TX_FLUSH;
                        else
                            state <= RX_GO;
                    end
                end

                TX_FLUSH: begin
                    TX_SEND <= 1'b1;
                    state <= TX_FLUSH_WAIT;
                end

                TX_FLUSH_WAIT: begin
                    if (TX_DONE)
                        state <= RX_CLR;
                end

                RX_CLR: begin
                    RX_CLEAR <= 1'b1;
                    state <= RX_CLR_WAIT;
                end

                RX_CLR_WAIT: begin
                    if (RX_CLEARED)
                        state <= IDLE;
                end

                default: state <= WAIT_KEY;
            endcase
        end
    end
endmodule
