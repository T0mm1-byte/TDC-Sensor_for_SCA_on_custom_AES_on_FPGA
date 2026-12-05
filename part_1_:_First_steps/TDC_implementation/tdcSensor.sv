`timescale 1ns / 1ps

// This module implements a TDC sensor

module tdcsensor #(
    parameter int N_INIT     = 64,     
    parameter int N_CARRY4   = 32
)(
    input  logic                            SAMPLE_CLK,
    output logic [$clog2(4*N_CARRY4+1)-1:0] CODE       
);
    localparam int NTAP = 4*N_CARRY4;

    (* dont_touch = "true" *) logic [N_INIT:0] init_chain;
    assign init_chain[0] = SAMPLE_CLK;

    genvar j;
    generate
        for (j = 0; j < N_INIT; j++) begin 
            (* dont_touch = "true" *)
            LUT1 #(.INIT(2'b10)) u_buf (
                .O  (init_chain[j+1]),
                .I0 (init_chain[j])
            );
        end
    endgenerate

    wire launch = init_chain[N_INIT];

    (* dont_touch = "true" *) wire [NTAP-1:0] co;
    wire [NTAP-1:0] o_unused;

    genvar i;
    generate
        for (i = 0; i < N_CARRY4; i++) begin 
            if (i == 0) begin 
                CARRY4 u_c4 (
                    .CO (co[3:0]), .O (o_unused[3:0]),
                    .CI (1'b0), .CYINIT (launch), .DI (4'b0000), .S (4'b1111)
                );
            end else begin 
                CARRY4 u_c4 (
                    .CO (co[4*i +: 4]), .O (o_unused[4*i +: 4]),
                    .CI (co[4*i-1]), .CYINIT (1'b0), .DI (4'b0000), .S (4'b1111)
                );
            end
        end
    endgenerate

    (* dont_touch = "true" *) wire [NTAP-1:0] therm_latched;
    generate
        for (i = 0; i < NTAP; i++) begin 
            LDCE u_lat (
                .Q (therm_latched[i]), .D (co[i]),
                .G (SAMPLE_CLK), .GE (1'b1), .CLR (1'b0)
            );
        end
    endgenerate

    logic [NTAP-1:0] therm_sync;
    always_ff @(negedge SAMPLE_CLK)
        therm_sync <= therm_latched;

    always_comb begin
        CODE = '0;
        for (int k=0; k<NTAP; k++)
            CODE = CODE + therm_sync[k];       
    end
endmodule
