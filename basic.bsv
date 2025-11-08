package basic;

import Vector :: *;
import FP32 :: *;
import fileio:: *;
import RegFile:: *;

`define MAX_TIME_STEPS 32
`define MAX_STATES     32
`define STATE_BITS     5
`define OBS_BITS       5
`define TIME_BITS      5

// Expanded state machine with more explicit states
typedef enum {
    IDLE, 
    READ_INPUT, 
    PROCESS_INPUT,
    
    // Forward pass t=0
    FWD_T0_REQ_INIT, 
    FWD_T0_WAIT_INIT,
    FWD_T0_REQ_EMIT, 
    FWD_T0_WAIT_EMIT,
    FWD_T0_STORE,
    
    // Forward pass t>0
    FWD_T_REQ_TRANS, 
    FWD_T_WAIT_TRANS,
    FWD_T_CHECK_MAX,
    FWD_T_REQ_EMIT, 
    FWD_T_WAIT_EMIT,
    FWD_T_STORE,
    
    // Backtracking
    PRE_BACKTRACK, 
    BT_REQ_PATH_DATA,
    BT_WAIT_PATH_DATA,
    BT_REQ_BACKTRACK,
    BT_WAIT_BACKTRACK,
    BT_STORE,
    
    // Output
    OUTPUT_REQ_STATE,
    OUTPUT_WAIT_STATE,
    OUTPUT_WRITE,
    OUTPUT_MAX_PROB,
    
    FINISH
} ViterbiState deriving(Bits, Eq, Bounded);

typedef enum {BT_MEM, PATH_MEM} MEMTYPE deriving (Bits, Eq);

typedef struct {
    FILETYPE filetype;
    Bit#(10) address;
} FileReadRequest deriving (Bits, Eq);

typedef struct {
    MEMTYPE mem_type;
    Bit#(10) address;
    Bit#(6) value;
} ScratchpadWriteRequest deriving (Bits, Eq);

interface Ifc_viterbi;
    method Bool      isDone();
    method Action    start(Bit#(`STATE_BITS) num_states, Bit#(`OBS_BITS) num_observations);
    method Maybe#(FileReadRequest) getFileReadRequest();
    method Action setFileReadData(Bit#(32) data);
    method Maybe#(Bit#(32)) getOutputData();
    method Action clearOutputData();
    method Maybe#(ScratchpadWriteRequest) getScratchpadWriteRequest();
    method Action clearScratchpadRequest();
endinterface : Ifc_viterbi

(* synthesize *)
module mkViterbi (Ifc_viterbi);
    Reg#(Maybe#(FileReadRequest)) file_read_req          <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) file_read_data                <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) output_data                   <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadWriteRequest)) scratchpad_req  <- mkReg(tagged Invalid);
    
    Reg#(Bit#(`STATE_BITS)) num_states                   <- mkRegU;
    Reg#(Bit#(`OBS_BITS)) num_observations               <- mkRegU;
    Reg#(Bit#(10)) input_position                        <- mkReg(0);
    Reg#(Bit#(32)) current_observation                   <- mkRegU;
    
    Reg#(ViterbiState) state                             <- mkReg(IDLE);
    Reg#(Bit#(`TIME_BITS)) time_step                     <- mkReg(0);
    Reg#(Bit#(`TIME_BITS)) max_time_step                 <- mkReg(0);
    Reg#(Bit#(`STATE_BITS)) i                            <- mkReg(0);
    Reg#(Bit#(`STATE_BITS)) j                            <- mkReg(0);
    
    Vector#(2, Vector#(`MAX_STATES, Reg#(FP32))) viterbi_probs <- replicateM(replicateM(mkRegU));
    
    Reg#(FP32) max_prob                                  <- mkRegU;
    Reg#(Bit#(`STATE_BITS)) best_prev_state              <- mkRegU;
    
    Ifc_adder adder_module                               <- mkAdder;

    // ===== INPUT READING =====
    rule request_input_observation (state == READ_INPUT);
        file_read_req <= tagged Valid FileReadRequest{filetype: I, address: input_position};
        state <= PROCESS_INPUT;
    endrule

    rule process_input_observation (state == PROCESS_INPUT && isValid(file_read_data));
        let observation_value = fromMaybe(?, file_read_data);
        file_read_data <= tagged Invalid;
        
        if (j == 1) begin
            output_data <= tagged Valid 'hffffffff;
            j <= 0;
        end
        
        if (observation_value == 'b0)
            state <= FINISH;
        else if (observation_value == 'hffffffff) begin
            time_step <= time_step - 1;
            state <= PRE_BACKTRACK;
        end
        else if (time_step == 0)
            state <= FWD_T0_REQ_INIT;
        else
            state <= FWD_T_REQ_TRANS;
            
        current_observation <= observation_value;
        input_position <= input_position + 1;
    endrule

    // ===== FORWARD PASS T=0 =====
    rule forward_t0_request_initial_prob (state == FWD_T0_REQ_INIT);
        file_read_req <= tagged Valid FileReadRequest{filetype: A, address: zeroExtend(j)};
        state <= FWD_T0_WAIT_INIT;
    endrule

    rule forward_t0_wait_initial_prob (state == FWD_T0_WAIT_INIT && isValid(file_read_data));
        viterbi_probs[0][j] <= unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        state <= FWD_T0_REQ_EMIT;
    endrule

    rule forward_t0_request_emission_prob (state == FWD_T0_REQ_EMIT);
        Bit#(10) emission_addr = zeroExtend(j) * zeroExtend(num_observations) + truncate(current_observation) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: B, address: emission_addr};
        state <= FWD_T0_WAIT_EMIT;
    endrule

    rule forward_t0_wait_emission_prob (state == FWD_T0_WAIT_EMIT && isValid(file_read_data));
        viterbi_probs[0][j] <= adder_module.getAddition(viterbi_probs[0][j], unpack(fromMaybe(?, file_read_data)));
        file_read_data <= tagged Invalid;
        state <= FWD_T0_STORE;
    endrule

    rule forward_t0_store (state == FWD_T0_STORE);
        scratchpad_req <= tagged Valid ScratchpadWriteRequest{mem_type: BT_MEM, address: zeroExtend(j), value: 0};
        
        if (j + 1 >= num_states) begin
            j <= 0;
            time_step <= 1;
            state <= READ_INPUT;
        end else begin
            j <= j + 1;
            state <= FWD_T0_REQ_INIT;
        end
    endrule

    // ===== FORWARD PASS T>0 =====
    rule forward_t_request_transition_prob (state == FWD_T_REQ_TRANS);
        Bit#(10) trans_addr = (zeroExtend(i) + 1) * zeroExtend(num_states) + zeroExtend(j);
        file_read_req <= tagged Valid FileReadRequest{filetype: A, address: trans_addr};
        state <= FWD_T_WAIT_TRANS;
    endrule

    rule forward_t_wait_transition_prob (state == FWD_T_WAIT_TRANS && isValid(file_read_data));
        let transition_prob = unpack(fromMaybe(?, file_read_data));
        let candidate_prob = adder_module.getAddition(viterbi_probs[~time_step[0]][i], transition_prob);
        file_read_data <= tagged Invalid;
        
        if (i == 0 || isGreaterThan(candidate_prob, max_prob)) begin
            max_prob <= candidate_prob;
            best_prev_state <= i;
        end
        
        state <= FWD_T_CHECK_MAX;
    endrule

    rule forward_t_check_max (state == FWD_T_CHECK_MAX);
        if (i + 1 < num_states) begin
            i <= i + 1;
            state <= FWD_T_REQ_TRANS;
        end else
            state <= FWD_T_REQ_EMIT;
    endrule

    rule forward_t_request_emission (state == FWD_T_REQ_EMIT);
        Bit#(10) emission_addr = zeroExtend(j) * zeroExtend(num_observations) + truncate(current_observation) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: B, address: emission_addr};
        state <= FWD_T_WAIT_EMIT;
    endrule

    rule forward_t_wait_emission (state == FWD_T_WAIT_EMIT && isValid(file_read_data));
        let emission_prob = unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        
        let current_buffer = time_step[0];
        viterbi_probs[current_buffer][j] <= adder_module.getAddition(max_prob, emission_prob);
        
        state <= FWD_T_STORE;
    endrule

    rule forward_t_store (state == FWD_T_STORE);
        Bit#(10) backtrack_addr = zeroExtend(time_step) * `MAX_TIME_STEPS + zeroExtend(j);
        scratchpad_req <= tagged Valid ScratchpadWriteRequest{mem_type: BT_MEM, address: backtrack_addr, value: zeroExtend(best_prev_state + 1)};
        
        i <= 0;
        
        if (j + 1 >= num_states) begin
            j <= 0;
            time_step <= time_step + 1;
            state <= READ_INPUT;
        end else begin
            j <= j + 1;
            state <= FWD_T_REQ_TRANS;
        end
    endrule

    // ===== BACKTRACKING =====
    rule prepare_backtrack (state == PRE_BACKTRACK);
        let prob_buffer = time_step[0];
        let current_prob = viterbi_probs[prob_buffer][i];
        let current_best = best_prev_state;
        
        if (i == 0 || isGreaterThan(current_prob, max_prob)) begin
            max_prob <= current_prob;
            best_prev_state <= i;
            current_best = i;
        end
        
        if (i + 1 >= num_states) begin
            max_time_step <= time_step + 1;
            scratchpad_req <= tagged Valid ScratchpadWriteRequest{mem_type: PATH_MEM, address: zeroExtend(time_step), value: zeroExtend(current_best + 1)};
            i <= 0;
            time_step <= time_step - 1;
            state <= BT_REQ_PATH_DATA;
        end else
            i <= i + 1;
    endrule

    rule backtrack_request_path_data (state == BT_REQ_PATH_DATA);
        file_read_req <= tagged Valid FileReadRequest{filetype: M2, address: zeroExtend(time_step) + 1};
        state <= BT_WAIT_PATH_DATA;
    endrule

    rule backtrack_wait_path_data (state == BT_WAIT_PATH_DATA && isValid(file_read_data));
        Bit#(10) backtrack_addr = (zeroExtend(time_step) + 1) * `MAX_TIME_STEPS + truncate(fromMaybe(?, file_read_data)) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: M, address: backtrack_addr};
        file_read_data <= tagged Invalid;
        state <= BT_WAIT_BACKTRACK;
    endrule

    rule backtrack_wait_backtrack (state == BT_WAIT_BACKTRACK && isValid(file_read_data));
        scratchpad_req <= tagged Valid ScratchpadWriteRequest{mem_type: PATH_MEM, address: zeroExtend(time_step), value: truncate(fromMaybe(?, file_read_data))};
        file_read_data <= tagged Invalid;
        state <= BT_STORE;
    endrule

    rule backtrack_store_path (state == BT_STORE);
        if (time_step == 0) begin
            time_step <= 0;
            state <= OUTPUT_REQ_STATE;
        end else begin
            time_step <= time_step - 1;
            state <= BT_REQ_PATH_DATA;
        end
    endrule

    // ===== OUTPUT =====
    rule output_request_state (state == OUTPUT_REQ_STATE && time_step < max_time_step);
        file_read_req <= tagged Valid FileReadRequest{filetype: M2, address: zeroExtend(time_step)};
        state <= OUTPUT_WAIT_STATE;
    endrule

    rule output_wait_state (state == OUTPUT_WAIT_STATE && isValid(file_read_data));
        Bit#(32) padded_state = fromMaybe(?, file_read_data);
        file_read_data <= tagged Invalid;
        output_data <= tagged Valid padded_state;
        state <= OUTPUT_WRITE;
    endrule

    rule output_write_state (state == OUTPUT_WRITE);
        time_step <= time_step + 1;
        
        if (time_step + 1 >= max_time_step)
            state <= OUTPUT_MAX_PROB;
        else
            state <= OUTPUT_REQ_STATE;
    endrule

    rule output_max_probability (state == OUTPUT_MAX_PROB && !isValid(output_data));
        output_data <= tagged Valid pack(max_prob);
        time_step <= 0;
        j <= 1;
        state <= READ_INPUT;
    endrule

    rule finish_execution (state == FINISH && !isValid(output_data));
        output_data <= tagged Valid 'b0;
        state <= IDLE;
    endrule

    // ===== METHODS =====
    method Action start (Bit#(`STATE_BITS) num_states_, Bit#(`OBS_BITS) num_observations_);
        if (state == IDLE) begin
            num_states <= num_states_;
            num_observations <= num_observations_;
            state <= READ_INPUT;
        end
    endmethod

    method Bool isDone ();
        return state == IDLE && !isValid(output_data);
    endmethod

    method Maybe#(FileReadRequest) getFileReadRequest();
        return file_read_req;
    endmethod

    method Action setFileReadData(Bit#(32) data);
        file_read_data <= tagged Valid data;
        file_read_req <= tagged Invalid;
    endmethod

    method Maybe#(Bit#(32)) getOutputData();
        return output_data;
    endmethod
    
    method Action clearOutputData();
        output_data <= tagged Invalid;
    endmethod

    method Maybe#(ScratchpadWriteRequest) getScratchpadWriteRequest();
        return scratchpad_req;
    endmethod

    method Action clearScratchpadRequest();
        scratchpad_req <= tagged Invalid;
    endmethod

endmodule : mkViterbi

// Testbench remains the same
module mkViterbi_tb (Empty);
    Ifc_viterbi viterbi <- mkViterbi;
    Ifc_fileio fileio_handler <- mkFileIOHandler;

    Reg#(Bit#(2)) testbench_state <- mkReg(0);
    Reg#(Maybe#(FileReadRequest)) pending_file_req <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) pending_output <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadWriteRequest)) pending_scratchpad_req <- mkReg(tagged Invalid);

    RegFile#(Bit#(10), Bit#(6)) scratchpad <- mkRegFileFull;
    RegFile#(Bit#(10), Bit#(6)) scratchpad_path <- mkRegFileFull;

    rule initialize_test (testbench_state == 0);
        let num_states = truncate(fileio_handler.inputPortA(N, 'b0));
        let num_observations = truncate(fileio_handler.inputPortB(N, 'b1));
        viterbi.start(num_states, num_observations);
        testbench_state <= 1;
    endrule

    rule capture_file_read_request (testbench_state == 1 && isValid(viterbi.getFileReadRequest()) && !isValid(pending_file_req));
        pending_file_req <= viterbi.getFileReadRequest();
    endrule
    
    rule service_file_read_request (testbench_state == 1 && isValid(pending_file_req));
        let request = fromMaybe(?, pending_file_req);
        Bit#(32) data;
        if (request.filetype == M)
            data = zeroExtend(scratchpad.sub(request.address));
        else if (request.filetype == M2)
            data = zeroExtend(scratchpad_path.sub(request.address));
        else
            data = fileio_handler.inputPortA(request.filetype, request.address);
        viterbi.setFileReadData(data);
        pending_file_req <= tagged Invalid;
    endrule

    rule capture_output_data (testbench_state == 1 && isValid(viterbi.getOutputData()) && !isValid(pending_output));
        pending_output <= viterbi.getOutputData();
    endrule

    rule write_output_data (testbench_state == 1 && isValid(pending_output));
        viterbi.clearOutputData();
        fileio_handler.outputPort(fromMaybe(?, pending_output));
        pending_output <= tagged Invalid;
    endrule

    rule capture_scratchpad_request (testbench_state == 1 && isValid(viterbi.getScratchpadWriteRequest()) && !isValid(pending_scratchpad_req));
        pending_scratchpad_req <= viterbi.getScratchpadWriteRequest();
    endrule

    rule service_scratchpad_request (testbench_state == 1 && isValid(pending_scratchpad_req));
        let request = fromMaybe(?, pending_scratchpad_req);
        if (request.mem_type == BT_MEM) scratchpad.upd(request.address, zeroExtend(request.value));
        else scratchpad_path.upd(request.address, request.value);
        viterbi.clearScratchpadRequest();
        pending_scratchpad_req <= tagged Invalid;
    endrule

    rule wait_for_completion (testbench_state == 1 && viterbi.isDone());
        testbench_state <= 2;
    endrule

    rule finish_testbench (testbench_state == 2);
        $finish(0);
    endrule
endmodule : mkViterbi_tb

endpackage : basic