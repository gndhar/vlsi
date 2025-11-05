package basic;

import RegFile :: *;
import Vector :: *;
import DReg :: *;
import FPAdder :: *;
// import fileio:: *;

typedef enum {IDLE, INPUT_RD, INPUT_FWD, PRE_BACKWD, BACKWD, FLUSH, FINISH} STATE deriving(Bits, Eq, Bounded);

// function String stateToString(STATE s);
//     case (s)
//         IDLE:       return "IDLE";
//         // SETUP:      return "SETUP";
//         INPUT_RD:   return "INPUT_RD";
//         INPUT_FWD:  return "INPUT_FWD";
//         PRE_BACKWD: return "PRE_BACKWD";
//         BACKWD:     return "BACKWD";
//         FLUSH:      return "FLUSH";
//         FINISH:     return "FINISH";
//     endcase
// endfunction

interface Ifc_viterbi;
    method Bool   isDone();
    method Action start();
endinterface : Ifc_viterbi

(* synthesize *)

module mkViterbi (Ifc_viterbi);
    // Ifc_fileio fileiohandler                           <- mkFileIOHandler();
    RegFile#(Bit#(32), Bit#(32)) readFileN             <- mkRegFileFullLoad(`N_FILENAME);
    RegFile#(Bit#(32), Bit#(32)) readFileA             <- mkRegFileFullLoad(`A_FILENAME);
    RegFile#(Bit#(32), Bit#(32)) readFileB             <- mkRegFileFullLoad(`B_FILENAME);
    RegFile#(Bit#(32), Bit#(32)) readFileI             <- mkRegFileFullLoad(`I_FILENAME);
    Reg#(Bool)                   isOutputReady         <- mkReg(False);
    Reg#(File)                   outputFile            <- mkReg(InvalidFile);

    Reg#(Bit#(32)) n                                   <- mkRegU;
    Reg#(Bit#(32)) m                                   <- mkRegU;
    Reg#(Bit#(32)) inputPos                            <- mkReg(0);
    Reg#(Bit#(32)) inputData                           <- mkRegU;
    Reg#(STATE) state                                  <- mkReg(IDLE);
    Reg#(Bit#(32)) t                                   <- mkReg(0);
    Reg#(Bit#(32)) max_t                               <- mkReg(0);
    Reg#(Bit#(32)) i                                   <- mkReg(0);
    Reg#(Bit#(32)) j                                   <- mkReg(0);
    Reg#(Vector#(2, Vector#(32, FP32))) probab         <- mkReg(newVector);
    Reg#(Vector#(40, Vector#(32, Bit#(32)))) bt        <- mkReg(newVector);
    Reg#(FP32) max_val                                 <- mkRegU;
    Reg#(Bit#(32)) max_state                           <- mkRegU;
    Reg#(Vector#(40, Bit#(32))) path                   <- mkReg(newVector);

    rule openFile (!isOutputReady);
        // let f <- $fopen(`O_FILENAME, "w");
        // if (f != InvalidFile) begin
        //     outputFile <= f;
        //     isOutputReady <= True;
            // $display("Success: Opened file: %s", `O_FILENAME);
        // end
        // else begin
            // $display("Error: Could not open file: %s", `O_FILENAME);
        //     $finish(0);
        // end
    endrule

    rule input_read (state == INPUT_RD);
        // let inputValue = fileiohandler.inputPortA(I, inputPos);
        let inputValue = readFileI.sub(inputPos);
        if (j == 1)
        begin
            // fileiohandler.outputPort('hffffffff);
            // $fwrite(outputFile, "%08h\n", 'hffffffff);
            j <= 0;
        end
        if (inputValue == 'b0)
            state <= FINISH;
        else if (inputValue == 'hffffffff)
        begin
            t <= t - 1;
            state <= PRE_BACKWD;
        end
        else
            state <= INPUT_FWD;
        inputData <= inputValue;
        inputPos <= inputPos + 1;
    endrule : input_read

    rule input_fwd_t0 (state == INPUT_FWD && t==0);
        FP32 a_0j  = unpack(readFileA.sub(j));
        FP32 b_jo1 = unpack(readFileB.sub(j*m + inputData - 1));
        probab[0][j] <= adder(a_0j, b_jo1);
        // $display("FP32Add: %08h + %08h = %08h", a_0j, b_jo1, adder(a_0j, b_jo1));
        // $display("probab %d %d %08h", 0, j, adder(a_0j, b_jo1));
        bt[0][j] <= 0;
        // $display("bt write %d %d %d", 0, j, 0);

        if (j + 1 >= n)
        begin
            j <= 0;
            t <= 1;
            state <= INPUT_RD;
        end
        else
            j <= j + 1;
    endrule : input_fwd_t0

    rule input_fwd_t (state == INPUT_FWD && t > 0);
        let temp;
        let prob;
        let max_value_curr = max_val;
        let max_state_curr = max_state;
        if (t[0] == 0)
        begin
            temp = 'b0;
            prob = 'b1;
        end
        else
        begin
            temp = 'b1;
            prob = 'b0;
        end
        FP32 a_ij = unpack(readFileA.sub((i+1)*n + j));
        FP32 b_jot = unpack(readFileB.sub(j*m + inputData - 1));
        let value = adder(adder(probab[prob][i], a_ij), b_jot);
        // $display("%08h = %08h + %08h + %08h", value, probab[prob][i], a_ij, b_jot);
        // $display("CMP: %08h %08h %b", value, max_value_curr, isGreaterThan(value, max_value_curr));
        if (i == 0 || isGreaterThan(value, max_value_curr))
        begin
            max_value_curr = value;
            max_val <= value;
            max_state <= i;
            max_state_curr = i;
        end
        let next_i = i + 1;
        let next_j = j + 1;
        let next_t = t + 1;

        if (next_i >= n)
        begin
            i <= 0;
            probab[temp][j] <= max_value_curr;
            // $display("probab %d %d %08h", t, j, max_value_curr);
            bt[t][j] <= max_state_curr + 1;
            // $display("bt write %d %d %d", t, j, max_state + 1);
            if (next_j >= n)
            begin
                j <= 0;
                if (next_t >= 40)
                begin
                    // $display("t overflow");
                    state <= FINISH; // handle better
                end
                else
                begin
                    t <= t + 1;
                    state <= INPUT_RD;
                end
            end
            else
                j <= j + 1;
        end
        else
            i <= i + 1;

    endrule : input_fwd_t

    rule pre_backwd (state == PRE_BACKWD);
        let prob = t[0];
        let value = probab[prob][i];
        let max_state_curr = max_state;

        if (i == 0 || isGreaterThan(value, max_val))
        begin
            max_val <= value;
            max_state <= i;
            max_state_curr = i;
            // $display("found next best: %08h %08h %d", value, max_val, i);
        end

        if (i + 1 >= n)
        begin
            max_t <= t + 1;
            path[t] <= max_state_curr + 1;
            // $display("path write: %d %d", t, max_state_curr + 1);
            i <= 0;
            t <= t - 1;
            state <= BACKWD;
        end
        else
            i <= i + 1;
    endrule : pre_backwd

    rule backwd (state == BACKWD);
        path[t] <= bt[t+1][path[t+1] - 1];
        // $display("bt read %d %d %d", t + 1, path[t + 1], bt[t+1][path[t+1]]);
        // $display("path write: %d %d", t, bt[t+1][path[t+1]]);

        if (0 >= t)
        begin
            t <= 0;
            state <= FLUSH;
        end
        else
            t <= t - 1;
    endrule : backwd

    rule flsh (state == FLUSH && t < max_t);
        // $display("%08h", path[t]);
        // fileiohandler.outputPort(path[t]);
        // $fwrite(outputFile, "%08h\n", path[t]);
        t <= t + 1;
    endrule : flsh

    rule flush_maxprob (state == FLUSH && t >= max_t);
        // $display("%08h", max_val); // fix this later
        // fileiohandler.outputPort(pack(max_val));
        // $fwrite(outputFile, "%08h\n", pack(max_val));
        t <= 0;
        j <= 1;
        state <= INPUT_RD;
    endrule : flush_maxprob

    rule finish (state == FINISH);
        // $display("%08h", 0);
        // fileiohandler.outputPort(0);
        // $fwrite(outputFile, "%08h", 0);
        // $finish(0);
    endrule : finish

    // rule print_state;
    //     $display("STATE: %s", stateToString(state));
    //     $display("t: %d", t);
    //     $display("i: %d", i);
    //     $display("j: %d", j);
    // endrule : print_state

    method Action start ();
        if (state == IDLE)
        begin
            n <= readFileN.sub(0);
            m <= readFileN.sub(1);
            state <= INPUT_RD;
        end
    endmethod : start

    method Bool isDone ();
        return state == FINISH;
    endmethod : isDone

endmodule : mkViterbi

module mkViterbi_tb (Empty);
    Ifc_viterbi viterbi <- mkViterbi;
    Reg#(Bit#(2)) state <- mkReg(0);

    rule start_testing (state == 0);
        viterbi.start();
        state <= 1;
    endrule : start_testing

    rule await (state == 1 && viterbi.isDone());
        state <= 2;
    endrule : await

    rule finish (state == 2);
        $finish(0);
    endrule : finish
endmodule : mkViterbi_tb

endpackage : basic
