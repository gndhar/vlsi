package basic;

import RegFile :: *;
import Vector :: *;
import DReg :: *;
import FPAdder :: *;

typedef enum {SETUP, INPUT_RD, INPUT_FWD, FINISH, FLUSH} STATE deriving(Bits, Eq, Bounded);

module mkViterbi (Empty);
    RegFile#(Bit#(32), Bit#(32)) readFileN             <- mkRegFileFullLoad("./test-cases/small/N_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileA             <- mkRegFileFullLoad("./test-cases/small/A_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileB             <- mkRegFileFullLoad("./test-cases/small/B_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileInput         <- mkRegFileFullLoad("./test-cases/small/input_small.dat");
    Reg#(Bit#(32)) n                                   <- mkRegU;
    Reg#(Bit#(32)) m                                   <- mkRegU;
    Reg#(Bit#(32)) inputPos                            <- mkReg(0);
    Reg#(Bit#(32)) inputData                           <- mkRegU;
    Reg#(STATE) state                                  <- mkReg(SETUP);
    Reg#(Bit#(32)) t                                   <- mkReg(0);
    Reg#(Bit#(32)) i                                   <- mkReg(0);
    Reg#(Bit#(32)) j                                   <- mkReg(0);
    Reg#(Vector#(10, Bit#(32))) prob1                  <- mkReg(newVector);
    Reg#(Vector#(10, Bit#(32))) prob2                  <- mkReg(newVector);
    Reg#(Vector#(10, Vector#(10, Bit#(32)))) bt        <- mkReg(newVector);

    rule setup (state == SETUP);
        n <= readFileN.sub('b0);
        m <= readFileN.sub('b1);
        state <= INPUT_RD;
    endrule : setup

    rule input_read (state == INPUT_RD);
        let inputValue = readFileInput.sub(inputPos);
        if (inputValue == 'b0)
            state <= FINISH;
        else if (inputValue == 'hffffffff)
            state <= FLUSH;
        else
            state <= INPUT_FWD;
        inputData <= inputValue;
        inputPos <= inputPos + 1;
    endrule : input_read

    rule input_fwd (state == INPUT_FWD);
        if (t % 2 == 0)
        begin
            let prob = prob1;
            let temp = prob2;
        end
        else
        begin
            let prob = prob2;
            let temp = prob1;
        end
        if (t == 0)
        begin
            FP32 a_0j  = unpack(readFileA.sub(j));
            FP32 b_jo1 = unpack(readFileB.sub(j*m + inputData - 1));
            temp[j] <= pack(adder(a_0j, b_jo1));
        end
        else
        begin

        end

        if (j + 1 >= n)
            j <= 0;
            t <= t + 1;
            state <= INPUT_RD;
        else
            j <= j + 1;

    endrule : input_fwd

endmodule : mkViterbi

endpackage : basic