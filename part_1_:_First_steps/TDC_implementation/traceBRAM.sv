`timescale 1ns / 1ps

// This module implements a storage for measurements

module tracebram #(
    parameter int  DATA_W = 8,
    parameter int  DEPTH  = 65536,
    localparam int ADDR_W = $clog2(DEPTH)
)(
    input  logic              CLK,
    input  logic              RST,
    input  logic              WR_EN,
    input  logic [DATA_W-1:0] WR_DATA,
    input  logic              DUMP,       
    input  logic              TX_BUSY,
    output logic              FULL,
    output logic              DUMPING,
    output logic [DATA_W-1:0] TX_DATA,
    output logic              TX_SEND
);

    typedef enum logic [2:0] {
        WRITE,
        READ,
        SEND_BYTE,
        WAIT_BUSY,
        WAIT_DONE
    } state_t;

    (* ram_style = "block" *) logic [DATA_W-1:0] mem [0:DEPTH-1];

    state_t            state;
    logic [ADDR_W:0]   wr_cnt;   
    logic [ADDR_W:0]   rd_cnt;    
    logic              we;
    logic [ADDR_W-1:0] waddr;
    logic [DATA_W-1:0] wdata;
    logic [DATA_W-1:0] rdata;

    assign FULL    = (wr_cnt == DEPTH);
    assign DUMPING = (state != WRITE);

    always_comb begin
        we    = 1'b0;
        waddr = wr_cnt[ADDR_W-1:0];
        wdata = WR_DATA;
        if (state == WRITE)
            we = WR_EN && !FULL && !DUMP;
        else if (state == WAIT_DONE && !TX_BUSY) begin
            we    = 1'b1;
            waddr = rd_cnt[ADDR_W-1:0];
            wdata = '0;
        end
    end

    always_ff @(posedge CLK)
        if (we)
            mem[waddr] <= wdata;

    always_ff @(posedge CLK)
        rdata <= mem[rd_cnt[ADDR_W-1:0]];

    always_ff @(posedge CLK) begin
        if (RST) begin
            wr_cnt <= '0;
            rd_cnt <= '0;
            TX_DATA <= '0;
            TX_SEND <= 1'b0;
            state <= WRITE;
        end else begin
            case (state)
                WRITE: begin
                    if (DUMP) begin
                        rd_cnt <= '0;
                        if (wr_cnt != 0)
                            state <= READ;
                    end else if (we)
                        wr_cnt <= wr_cnt + 1'b1;
                end

                READ: begin
                    state <= SEND_BYTE;
                end

                SEND_BYTE: begin
                    TX_DATA <= rdata;
                    TX_SEND <= 1'b1;
                    state <= WAIT_BUSY;
                end

                WAIT_BUSY: begin
                    TX_SEND <= 1'b0;
                    if (TX_BUSY)
                        state <= WAIT_DONE;
                end

                WAIT_DONE: begin
                    if (!TX_BUSY) begin
                        if (rd_cnt + 1'b1 == wr_cnt) begin
                            wr_cnt <= '0;
                            rd_cnt <= '0;
                            state <= WRITE;
                        end else begin
                            rd_cnt <= rd_cnt + 1'b1;
                            state <= READ;
                        end
                    end
                end

                default: state <= WRITE;
            endcase
        end
    end

endmodule
