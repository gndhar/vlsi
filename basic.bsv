package basic;

import RegFile :: *;
import Vector :: *;
import DReg :: *;
import FP32 :: *;
import fileio:: *;

`define MAX_T      32
`define MAX_N      32
`define MAX_BSPACE 10

typedef enum {IDLE, INPUT_RD, INPUT_FWD_1, INPUT_FWD_2, PRE_BACKWD, BACKWD, FLUSH, FINISH} STATE deriving(Bits, Eq, Bounded);

typedef struct {
    FILETYPE filetype;
    Bit#(10) location;
} IREQTYPE deriving (Bits, Eq);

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

interface Memory;
    method Action    write(Bit#(10) location, Bit#(32) value);
    method Bit#(32)  read(Bit#(10) location);
endinterface : Memory

module mkMemory(Memory);
    RegFile#(Bit#(10), Bit#(32)) storage <- mkRegFileFull();

    method Action write(Bit#(10) location, Bit#(32) value);
        storage.upd(location, value);
    endmethod : write

    method Bit#(32) read(Bit#(10) location);
        return storage.sub(location);
    endmethod : read
endmodule : mkMemory

interface Ifc_viterbi;
    method Bool      isDone();
    method Action   start(Bit#(10) n_, Bit#(10) m_);
    method Maybe#(IREQTYPE) getReq();
    method Action setReqData(Bit#(32) data);

    method Maybe#(Bit#(32)) getOutData();
    method Action clearOutData();
endinterface : Ifc_viterbi

(* synthesize *)

module mkViterbi (Ifc_viterbi);
    Reg#(Maybe#(IREQTYPE)) data_req                     <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) data_val                     <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) out_val                      <- mkReg(tagged Invalid);
    // Ifc_fileio fileiohandler                            <- mkFileIOHandler;
    Reg#(Bit#(`MAX_BSPACE)) n                           <- mkRegU;
    Reg#(Bit#(`MAX_BSPACE)) m                           <- mkRegU;
    Reg#(Bit#(`MAX_BSPACE)) inputPos                    <- mkReg(0);
    Reg#(Bit#(32)) inputData                            <- mkRegU;
    Reg#(STATE) state                                   <- mkReg(IDLE);
    Reg#(Bit#(`MAX_BSPACE)) t                           <- mkReg(0);
    Reg#(Bit#(`MAX_BSPACE)) max_t                       <- mkReg(0);
    Reg#(Bit#(`MAX_BSPACE)) i                           <- mkReg(0);
    Reg#(Bit#(`MAX_BSPACE)) j                           <- mkReg(0);
    Reg#(Vector#(2, Vector#(`MAX_N, FP32))) probab      <- mkReg(newVector);
    Memory bt                                           <- mkMemory;
    Reg#(FP32) a_reg                                    <- mkRegU;
    Reg#(FP32) b_reg                                    <- mkRegU;
    Reg#(FP32) max_val                                  <- mkRegU;
    Reg#(Bit#(`MAX_BSPACE)) max_state                   <- mkRegU;
    Reg#(Vector#(`MAX_T, Bit#(`MAX_BSPACE))) path       <- mkReg(newVector);
    Ifc_adder adder_module                              <- mkAdder;

    rule input_read_req_send (state == INPUT_RD && !isValid(data_val) && !isValid(out_val));
        data_req <= tagged Valid IREQTYPE{filetype: I, location: inputPos};
        data_val <= tagged Invalid;
    endrule

    rule input_read (state == INPUT_RD && isValid(data_val));
        // let inputValue = fileiohandler.inputPortA(I, {'b0, inputPos});
        let inputValue = fromMaybe(?, data_val);
        data_val <= tagged Invalid;
        if (j == 1)
        begin
            // fileiohandler.outputPort('hffffffff);
            out_val <= tagged Valid 'hffffffff;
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
            state <= INPUT_FWD_1;
        inputData <= inputValue;
        inputPos <= inputPos + 1;
    endrule : input_read

    rule input_fwd_t0_a_req (state == INPUT_FWD_1 && t==0 && !isValid(data_val));
        data_req <= tagged Valid IREQTYPE{filetype: A, location: j};
        data_val <= tagged Invalid;
    endrule : input_fwd_t0_a_req

    rule input_fwd_t0_b_req (state == INPUT_FWD_1 && t == 0 && isValid(data_val));
        a_reg <= unpack(fromMaybe(?, data_val));
        data_val <= tagged Invalid;
        data_req <= tagged Valid IREQTYPE{filetype: B, location: j*m + inputData[9:0] - 1};
        state <= INPUT_FWD_2;
    endrule 

    rule input_fwd_t0_1(state == INPUT_FWD_2 && t == 0 && isValid(data_val));
        probab[0][j] <= adder_module.getAddition(a_reg, unpack(fromMaybe(?, data_val)));
        data_val <= tagged Invalid;
        bt.write(j, 0);

        if (j + 1 >= n)
        begin
            j <= 0;
            t <= 1;
            state <= INPUT_RD;
        end
        else
        begin
            j <= j + 1;
            state <= INPUT_FWD_1;
        end
    endrule : input_fwd_t0_1

    rule input_fwd_t_1 (state == INPUT_FWD_1 && t > 0 && !isValid(data_val));
        let temp;
        let prob;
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
        data_req <= tagged Valid IREQTYPE{filetype: A, location: (i+1)*n + j};
        data_val <= tagged Invalid;
        // FP32 a_ij = unpack(fileiohandler.inputPortA(A, {'b0, (i+1)*n + j}));
    endrule : input_fwd_t_1
    
    rule input_fwd_t_1_max_val (state == INPUT_FWD_1 && t > 0 && isValid(data_val));
        let value = adder_module.getAddition(probab[~t[0]][i], unpack(fromMaybe(?, data_val)));
        data_val <= tagged Invalid;
        if (i == 0 || isGreaterThan(value, max_val))
        begin
            max_val <= value;
            max_state <= i;
        end

        state <= INPUT_FWD_2;

    endrule : input_fwd_t_1_max_val

    rule input_fwd_t_2_no_roll (state == INPUT_FWD_2 && t > 0 && i + 1 < n);
        i <= i + 1;
        state <= INPUT_FWD_1;
    endrule : input_fwd_t_2_no_roll

    rule input_fwd_t_2_req_data (state == INPUT_FWD_2 && t > 0 && i + 1 >= n && !isValid(data_val));
        data_req <= tagged Valid IREQTYPE{filetype: B, location: j*m + inputData[9:0] - 1};
        data_val <= tagged Invalid;
    endrule : input_fwd_t_2_req_data

    rule input_fwd_t_2 (state == INPUT_FWD_2 && t > 0 && i + 1 >= n);
        let next_i = i + 1;
        let next_j = j + 1;
        let next_t = t + 1;

        i <= 0;
        // FP32 b_jot = unpack(fileiohandler.inputPortB(B, {'b0, (j*m + inputData[9:0] - 1)}));
        FP32 b_jot = unpack(fromMaybe(?, data_val));
        data_val <= tagged Invalid;
        let temp = t[0];
        probab[temp][j] <= adder_module.getAddition(max_val, b_jot);
        Bit#(10) btWriteLoc = (t * `MAX_T + j)[9:0];
        bt.write(btWriteLoc, {'b0, max_state + 1});
        if (next_j >= n)
        begin
            j <= 0;
            if (next_t >= `MAX_T)
            begin
                state <= FINISH; // handle better
            end
            else
            begin
                t <= next_t;
                state <= INPUT_RD;
            end
        end
        else
        begin
            j <= next_j;
            state <= INPUT_FWD_1;
        end

    endrule : input_fwd_t_2

    rule pre_backwd (state == PRE_BACKWD);
        let prob = t[0];
        let value = probab[prob][i];
        let max_state_curr = max_state;

        if (i == 0 || isGreaterThan(value, max_val))
        begin
            max_val <= value;
            max_state <= i;
            max_state_curr = i;
        end

        if (i + 1 >= n)
        begin
            max_t <= t + 1;
            path[t] <= max_state_curr + 1;
            i <= 0;
            t <= t - 1;
            state <= BACKWD;
        end
        else
            i <= i + 1;
    endrule : pre_backwd

    rule backwd (state == BACKWD);
        let readLoc = ((t + 1) * `MAX_T + path[t+1] - 1)[9:0];
        path[t] <= bt.read(readLoc)[9:0];

        if (0 >= t)
        begin
            t <= 0;
            state <= FLUSH;
        end
        else
            t <= t - 1;
    endrule : backwd

    rule flsh (state == FLUSH && t < max_t && !isValid(out_val));
        Bit#(32) padded_path = {'b0, path[t]};
        out_val <= tagged Valid padded_path;
        t <= t + 1;
    endrule : flsh

    rule flush_maxprob (state == FLUSH && t >= max_t && !isValid(out_val));
        out_val <= tagged Valid pack(max_val);
        // $display("%08h", 'hffffffff);
        t <= 0;
        j <= 1;
        state <= INPUT_RD;
    endrule : flush_maxprob

    rule finish (state == FINISH && !isValid(out_val));
        // $display("%08h", 0);
        // fileiohandler.outputPort(0);
        out_val <= tagged Valid 'b0;
        state <= IDLE;
        // $finish(0);
    endrule : finish

    // rule print_state;
    //     $display("STATE: %s", stateToString(state));
    //     $display("t: %d", t);
    //     $display("i: %d", i);
    //     $display("j: %d", j);
    // endrule : print_state

    method Action start (Bit#(10) n_, Bit#(10) m_);
        if (state == IDLE)
        begin
            n <= n_;
            m <= m_;
            state <= INPUT_RD;
        end
    endmethod : start

    method Bool isDone ();
        return state == IDLE && !isValid(out_val);
    endmethod : isDone

    method Maybe#(IREQTYPE) getReq();
        return data_req;
    endmethod : getReq

    method Action setReqData(Bit#(32) data);
        data_val <= tagged Valid data;
        data_req <= tagged Invalid;
    endmethod : setReqData

    method Maybe#(Bit#(32)) getOutData();
        return out_val;
    endmethod : getOutData
    method Action clearOutData();
        out_val <= tagged Invalid;
    endmethod : clearOutData

endmodule : mkViterbi

module mkViterbi_tb (Empty);
    Ifc_viterbi viterbi <- mkViterbi;
    Reg#(Bit#(2)) state <- mkReg(0);
    Ifc_fileio  fileiohandler <- mkFileIOHandler;
    Reg#(Maybe#(IREQTYPE)) inc_req <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) out_req <- mkReg(tagged Invalid);

    rule start_testing (state == 0);
        let n = fileiohandler.inputPortA(N, 'b0)[9:0];
        let m = fileiohandler.inputPortB(N, 'b1)[9:0];
        viterbi.start(n, m);
        state <= 1;
    endrule : start_testing

    rule feed_data_read (state == 1 && isValid(viterbi.getReq()) && !isValid(inc_req));
        inc_req <= viterbi.getReq();
    endrule : feed_data_read
    
    rule feed_data_write (state == 1 && isValid(inc_req));
        let req = fromMaybe(?, inc_req);
        let data = fileiohandler.inputPortA(req.filetype, {'b0, req.location});
        viterbi.setReqData(data);
        inc_req <= tagged Invalid;
    endrule : feed_data_write

    rule out_data_read (state == 1 && isValid(viterbi.getOutData()) && !isValid(out_req));
        // $display("receiving out data");
        out_req <= viterbi.getOutData();
        // viterbi.clearOutData();
    endrule : out_data_read

    rule out_data_write (state == 1 && isValid(out_req));
        viterbi.clearOutData();
        // $display("writing data: %08h", fromMaybe(?, out_req));
        fileiohandler.outputPort(fromMaybe(?, out_req));
        out_req <= tagged Invalid;
    endrule : out_data_write

    rule await (state == 1 && viterbi.isDone());
        state <= 2;
    endrule : await

    rule finish (state == 2);
        $finish(0);
    endrule : finish
endmodule : mkViterbi_tb

endpackage : basic
