# Part 1: First Steps

## Finding the Leakage Model

First thing to do is to analyze my AES implementation. Here's how it works: the communication protocol for transmitting and receiving 16-byte blocks is UART 8N1 (modules uartRX and uartTX). When uartRX gets a byte it transmits it to bufferRX that puts it in a 16x16 bytes matrix. When a button (which one depends on your constraints file) is pressed or when the matrix is full the FPGA starts to encrypt the blocks. While it's encrypting, bufferRX won't accept new bytes and the ones sent in this timespan will be lost. AesMode.sv coordinates the encryption and it can be modified to change mode of operation (here's the name, I will go with ECB). KeyScheduler.sv generates all the roundkeys from a fixed key at the reset. AesCore.sv implements the standard AES rounds and Sbox.sv is the LUT for AesCore's SubBytes and KeyScheduler's SubWord operations. When a block is encrypted AesMode sends it to bufferTX.sv that puts it in another 16x16 matrix. When all the blocks are encrypted, bufferTX starts sending the bytes to uartTX.sv that will transmit them. 

The module to look at for understanding the correct leakage model is obviously AesCore.sv so let's do it.

```systemverilog

            // other code

            assign SBOX_ADDR = blk;

            // other code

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

        // other code

```

My design uses one cycle per operation, that means four cycles for rounds from 1 to 9 and three cycles for round 10 (No MIX). This is different from the design used on my reference paper since it uses 32 bits data lines while mine uses 128 bits ones. It's also different (and less optimized) from the educational AES hardware implementation embedded in ChipWhisperers since there each round takes only a clock cycle. That's actually good news tho. In the NewAE implementation it's necessary to use the Hamming distance as leakage model in the last round since it doesn't have MixColumns and once the last roundkey is obtained with a CPA we must reverse the key expansion to get the original key. In my case I can attack the first round since the operations happen in different clock cycles. I can't use the Hamming weight as if in a software implementation though because here I don't have "clean" buses. 

I think the right idea is to use the "assign SBOX_ADDR = blk;" in my favor: in IDLE there is "blk <= BLOCK_IN;" so considering the assign and the combinational nature of Sbox.sv, in the same cycle after a certain delay there will be on SBOX_DATA (128 bits bus) Sbox[pt] because the first blk is pt. The first operation is then AddRoundKey (ARK) that computes pt^key. For the reasons said before in that same round there will be on SBOX_DATA Sbox[pt^key] and in the next cycle the state SUB will sample the bus and put it in blk. That means that in one cycle the value on SBOX_DATA changes from a known state to an unknown key-dependent state. It's the perfect target for a Hamming distance: HW[Sbox[pt]^Sbox[pt^key]] (the Hamming distance between two states can be computed as the Hamming weight of the XOR of the two states). 

The leakage idea seems kinda solid to me but there are lots of things that complicate the attack. The first is a 128 bits data bus. I will be looking for a correlation one byte at a time so the other 15 will be algorithmic noise, to make it work I'll need thousands of traces. The second thing is that, if I could identify the SBOX_DATA line on the board and attach there the oscilloscope I probably would be more confident but here I'm getting the voltage by measuring a clock's negedge delay in a chain of LUTs and latches and that is dependent on all the things that happen in all FPGA's data lines, not just SBOX_DATA, so there is other noise. I'm not sure I could overcome all this noise without using millions of traces (and I would still be doubtful). If I realize it's not feasible I will probably change the hardware implementation to something easier to attack with a TDC sensor.

## Preparing the Trojan

Now let's try to implement the sensor. I wrote tdcSensor.sv (that I will analyze in a minute), traceBRAM.sv to store the results and uartTDC.sv to transmit them. The dump of traceBRAM.sv activates with a DUMP signal. Probably later I will write a RX module for the TDC side to trigger it automatically but for now I will attach it to a button (if you look at Button.sv you will see a second button that isn't used for AES, here's the reason).

Let's look at tdcSensor.sv step by step:

```systemverilog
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
```

This part creates a chain of N_INIT LUTs. [LUT1](https://docs.amd.com/r/en-US/ug953-vivado-7series-libraries/LUT1) is a Xilinx primitive that implements the smallest look-up table possible: 1 bit input(.I0), 1 bit output(.O). In the documentation it is said that "The INIT parameter for the LUT primitive is what gives the LUT its logical value. By default, this value is zero, thus driving the output to a zero regardless of the input values (acting as a ground). However, in most cases a new INIT value must be determined in order to specify the logic function for the LUT primitive.", here's the reason for .INIT(2'b10) as parameter: I need each LUT to propagate its input, not to give always 0. This way I created a chain of N_INIT LUTs that slows the input creating an initial delay. The (* dont_touch = "true" *) in the declaration of init_chain is needed to avoid that Vivado's synthesizer crops it during the bitstream generation. "launch" is the last output of the delay chain.

```systemverilog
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
```

This part creates a chain of N_CARRY4 CARRY4s. [CARRY4](https://docs.amd.com/r/en-US/ug953-vivado-7series-libraries/CARRY4) is another Xilinx primitive that consists of 4 MUXes and 4 XOR gates connected between them and I will use it because, as said in the paper, it provides the best granularity for the observable part of the chain. .O is the XOR general data output and we couldn't care less about that so it's unused. .CO instead is the carry-out and it's the clock propagation that I want to measure. Each CARRY4 element provides 4 points to sample so a chain of N_CARRY4 CARRY4s gives 4*N_CARRY4 = NTAP observable stages. .DI is data input and I will keep it at 0 while .S is needed to propagate .CYINIT through MUXes instead of .DI so I will keep it at 0xF. .CYINIT will be used as input only in the first CARRY4, in the other ones I will use .CI, the carry cascade input, to propagate the signal. The result is an observable chain.

```systemverilog
    (* dont_touch = "true" *) wire [NTAP-1:0] therm_latched;
    generate
        for (i = 0; i < NTAP; i++) begin 
            LDCE u_lat (
                .Q (therm_latched[i]), .D (co[i]),
                .G (SAMPLE_CLK), .GE (1'b1), .CLR (1'b0)
            );
        end
    endgenerate
```

This part creates NTAP latches [LDCE](https://docs.amd.com/r/en-US/ug953-vivado-7series-libraries/LDCE) to create the transparent chain that I will sample. Each latch takes as data input .D its respective carry-out, the gate input .G is the clock, the gate enable .GE is always high while the clear .CLR is always low and the output .Q is put in an array called therm_latched.

```systemverilog
    logic [NTAP-1:0] therm_sync;
    always_ff @(negedge SAMPLE_CLK)
        therm_sync <= therm_latched;

    always_comb begin
        CODE = '0;
        for (int k=0; k<NTAP; k++)
            CODE = CODE + therm_sync[k];       
    end
```

Lastly, on the negedge the values of therm_latched are saved in therm_sync and its content will be something like 11111...10000... more 1s = less propagation delay = lower voltage used. There could be bubbles (11111...101000000...). In this [paper](https://lss.fnal.gov/archive/2009/pub/fermilab-pub-09-608-e.pdf) some advanced solutions are discussed. For now I decided to go the easier way and to simply count the number of 1s, put the result in a byte and store it in the BRAM. The idea is that even if there is a bubble the error is of 1 bit so it shouldn't have a big effect on correlation since I'm going to use 128 bit LDCE. Still, it's a big assumption considering what I said earlier about the noise, it could complicate things even more.

I think this is the simplest configuration of a TDC sensor I could do. Something I may try in the future is to use different clocks for AES and TDC sampling with the same frequency but different phase or with a faster clock for sampling as described in the paper (without significant improvements tho).

## Conclusion

In this part 1 I have written AES related modules and a hardware trojan to try to leak AES power consumption and recover its key through a CPA attack. Next time I'll put the modules together, write the Top.sv and Top.xdc files and do some tests to see which improvements are to be made (I'm not very optimistic about the current situation).


