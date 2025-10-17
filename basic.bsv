package basic;

import RegFile :: *;
import Vector :: *;
import DReg :: *;

typedef enum {READ_NM, PRE_COMPUTE, COMPUTE, POST_COMPUTE, COMPLETE} STATE deriving(Bits, Eq, Bounded);

module mkViterbi (Empty);
    RegFile#(Bit#(32), Bit#(32)) readFileN             <- mkRegFileFullLoad("./test-cases/small/N_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileA             <- mkRegFileFullLoad("./test-cases/small/A_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileB             <- mkRegFileFullLoad("./test-cases/small/B_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileInput         <- mkRegFileFullLoad("./test-cases/small/input_small.dat");
    Reg#(Maybe#(Bit#(32))) n                           <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) m                           <- mkReg(tagged Invalid);
    Reg#(STATE) state                                  <- mkReg(READ_NM);
    Reg#(Vector#(10, Vector#(10, Bit#(32)))) v_states  <- mkReg(newVector);
    Reg#(Vector#(10, Vector#(10, Bit#(32)))) backtrack <- mkReg(newVector);
    Reg#(Bit#(32)) count                               <- mkReg(0);
    Reg#(Bit#(32)) t                                   <- mkReg(1);
    Reg#(Bit#(32)) i                                   <- mkReg(0);
    Reg#(Bit#(32)) best_v_state                        <- mkReg(0);
    Reg#(Bit#(32)) best_v_idx                          <- mkReg(0);
    Reg#(Vector#(10, Bit#(32))) path                   <- mkReg(newVector);

    rule readNM (state == READ_NM);
        n <= tagged Valid readFileN.sub('b0);
        m <= tagged Valid readFileN.sub('b1);
        state <= PRE_COMPUTE;
    endrule : readNM

    rule precompute (state == PRE_COMPUTE && count < fromMaybe(10, n));
        // $display("%h", count);
        let inp = readFileInput.sub(0);
        if (inp != 0)
            v_states[0][count] <= readFileA.sub(count) + readFileB.sub(fromMaybe(0, n)*count + inp - 1);
        let next_count = count + 1;
        if (inp == 0 || next_count >= fromMaybe(10, n))
        begin
            state <= COMPUTE;
            count <= 0;
        end
        else
            count <= next_count;
    endrule : precompute

    rule decode (state == COMPUTE);
        // $display("%d %d %d", i, count, t);
        let inp = readFileInput.sub(t);
        let j = count;

        let val = v_states[t-1][i] + readFileA.sub(i*(fromMaybe(10, n)+1) + count) + readFileB.sub(count*fromMaybe(10, n) + inp - 1);

        if (i == 0 || val > v_states[t][j])
        begin
            v_states[t][j] <= val;
            backtrack[t][j] <= i + 1;
            best_v_state <= val;
            best_v_idx <= i + 1;
        end

        let next_i = i + 1;
        let next_j = j + 1;
        let next_t = t + 1;

        if (next_i >= fromMaybe(10, n))
        begin
            i <= 0;
            if (next_j >= fromMaybe(10, n))
            begin
                count <= 0;
                if (t >= 10 || inp == 0)
                begin
                    t <= t - 1;
                    state <= POST_COMPUTE;
                end
                else
                    t <= next_t;
            end
            else
                count <= next_j;
        end
        else
            i <= next_i;

    endrule : decode

    rule postcompute (state == POST_COMPUTE && t > 0);
        path[t] <= best_v_idx;
        best_v_idx <= backtrack[t+1][best_v_idx - 1];
        t <= t - 1;
        if (t - 1 <= 0)
            state <= COMPLETE;
    endrule : postcompute

    rule disp (state == COMPLETE);
        $display("%d", path[t]);
        t <= t + 1;
        if (t >= 9)
        begin
            $display("%d", best_v_state);
            $finish(0);
        end
        
    endrule : disp
    
endmodule : mkViterbi

endpackage : basic