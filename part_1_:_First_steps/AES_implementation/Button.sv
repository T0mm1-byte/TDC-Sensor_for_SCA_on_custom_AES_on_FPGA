`timescale 1ns / 1ps

module debounce #(
    parameter DEBOUNCE_CYCLES = 240000
)(
    input  logic CLK,
    input  logic RST,
    input  logic BTN,
    output logic PRESS
);

    logic b_meta, b_sync, b_stable, b_stable_d;
    logic [$clog2(DEBOUNCE_CYCLES)-1:0] b_count;

    always_ff @(posedge CLK) begin
        if (RST) begin
            b_meta <= 1'b0;
            b_sync <= 1'b0;
            b_stable <= 1'b0;
            b_stable_d <= 1'b0;
            b_count <= '0;
            PRESS <= 1'b0;
        end else begin
            b_meta <= BTN;
            b_sync <= b_meta;
            b_stable_d <= b_stable;

            if (b_sync == b_stable)
                b_count <= '0;
            else if (b_count == DEBOUNCE_CYCLES - 1) begin
                b_stable <= b_sync;
                b_count <= '0;
            end else
                b_count <= b_count + 1'b1;

            PRESS <= b_stable && !b_stable_d;
        end
    end
endmodule


module button #(
    parameter DEBOUNCE_CYCLES = 240000
)(
    input  logic CLK,
    input  logic RST,
    input  logic BTN_S,
    input  logic BTN_M,
    output logic START
);

    logic mode_press;

    debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) db_start (
        .CLK(CLK), .RST(RST), .BTN(BTN_S), .PRESS(START)
    );

    debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) db_mode (
        .CLK(CLK), .RST(RST), .BTN(BTN_M), .PRESS(mode_press)
    );

endmodule
