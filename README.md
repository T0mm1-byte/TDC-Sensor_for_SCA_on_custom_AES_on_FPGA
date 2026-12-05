# Implementing a TDC sensor to perform Side Channel Attacks on AES

Some months ago I implemented by hand AES-128 with a (vulnerable) custom mode of operation for my challenge [Eureka](https://github.com/T0mm1-byte/my-challenges/tree/main/srdnlenCTF/Eureka). After that I began to wonder whether a correct implementation of my AES (that means without the mode of operation) could still be vulnerable to a Side Channel Attack.

AES on hardware is always a bit trickier than its software counterpart to be attacked since it isn't standardized and the leakage model must be decided looking at its implementation. The real problem for me was to not have an oscilloscope or an H-probe to measure the power consumed. How could I get voltage samples without these tools?

Fortunately I found this [paper](https://past.date-conference.com/proceedings-archive/2018/pdf/0393.pdf) about a hardware trojan that can do indirect voltage measurements sharing just the clock line with the target AES modules.

This sensor is called TDC, Time-to-Digital Converter, and it works this way: when a new value is put on the bus, for example after the first AES round, the bits must change from the plaintext ones to the state_1's. The more bits have to change, the more power is required (Hamming Distance). More power required means more transistors must change their state and so there are more capacitances to charge/discharge. The TDC sensor is made of a series of LUTs to create a delay and then a chain of transparent latches that can, and will, be sampled. The input of this structure is the clock. After choosing an arbitrary length for the chain of latches, for example 128, the number of LUTs must be decided in a way to have on average the falling edge of the clock at half the latches. The more capacitances there are to charge/discharge, the more delay the clock will have in the chain and the shorter its negedge will be in the latches chain. The result is a thermometric value for each cycle that's correlated with power usage.

In this work (I don't know how many parts it will take) I'll try to implement a TDC sensor to recover the key from my FPGA. I will document my progress and my errors during this journey.

Right now there are:
- [part 1: first steps](https://github.com/T0mm1-byte/TDC-Sensor_for_SCA_on_custom_AES_on_FPGA/tree/main/part_1_%3A_First_steps)

My experiment setup is made of a Cmod A7-35T and a USB serial adapter. To program the FPGA I use Vivado.

<img width="2560" height="1922" alt="photo_5809711775388209491_w" src="https://github.com/user-attachments/assets/e603afb0-adf3-493a-944a-032002252064" />

Note: each directories will be without spaces (I'll use underscores instead) because Vivado doesn't like them.
