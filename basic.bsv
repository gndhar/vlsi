package basic;

import Vector :: *;
import FP32 :: *;
import fileio:: *;
import RegFile:: *;

`define MAX_TIME_STEPS 32
`define MAX_STATES     32
`define STATE_BITS     5   // log2(32) = 5 bits for state index
`define OBS_BITS       5   // log2(32) = 5 bits for observation index
`define TIME_BITS      5   // log2(32) = 5 bits for time step

typedef enum {IDLE, READ_INPUT, FORWARD_INIT, FORWARD_COMPUTE, PRE_BACKTRACK, BACKTRACK, OUTPUT_PATH, FINISH} ViterbiState deriving(Bits, Eq, Bounded);

typedef struct {
    FILETYPE filetype;
    Bit#(10) address;
} FileReadRequest deriving (Bits, Eq);

typedef struct {
    Bit#(10) address;
    Bit#(6) value;
} ScratchpadWriteRequest deriving (Bits, Eq);

interface Ifc_viterbi;
    method Bool      isDone();
    method Action    start(Bit#(`STATE_BITS) num_states, Bit#(`OBS_BITS) num_observations);

    // file input
    method Maybe#(FileReadRequest) getFileReadRequest();
    method Action setFileReadData(Bit#(32) data);

    // file output
    method Maybe#(Bit#(32)) getOutputData();
    method Action clearOutputData();

    // backtrack scratchpad access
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
    
    // Double-buffered probability arrays - converted to Vec(Reg)
    Vector#(2, Vector#(`MAX_STATES, Reg#(FP32))) viterbi_probs <- replicateM(replicateM(mkRegU));
    
    Reg#(FP32) max_prob                                  <- mkRegU;
    Reg#(Bit#(`STATE_BITS)) best_prev_state              <- mkRegU;
    
    // Optimal path array - converted to Vec(Reg) - stores state indices
    Vector#(`MAX_TIME_STEPS, Reg#(Bit#(`STATE_BITS))) optimal_path <- replicateM(mkRegU);
    
    Ifc_adder adder_module                               <- mkAdder;

    rule request_input_observation (state == READ_INPUT && !isValid(file_read_data) && !isValid(output_data));
        file_read_req <= tagged Valid FileReadRequest{filetype: I, address: input_position};
        file_read_data <= tagged Invalid;
    endrule

    rule process_input_observation (state == READ_INPUT && isValid(file_read_data));
        let observation_value = fromMaybe(?, file_read_data);
        file_read_data <= tagged Invalid;
        
        if (j == 1)
        begin
            output_data <= tagged Valid 'hffffffff;
            j <= 0;
        end
        
        if (observation_value == 'b0)
            state <= FINISH;
        else if (observation_value == 'hffffffff)
        begin
            time_step <= time_step - 1;
            state <= PRE_BACKTRACK;
        end
        else
            state <= FORWARD_INIT;
            
        current_observation <= observation_value;
        input_position <= input_position + 1;
    endrule : process_input_observation

    // Forward pass - Time step 0 initialization
    rule forward_t0_request_initial_prob (state == FORWARD_INIT && time_step == 0 && !isValid(file_read_data));
        file_read_req <= tagged Valid FileReadRequest{filetype: A, address: zeroExtend(j)};
        file_read_data <= tagged Invalid;
    endrule : forward_t0_request_initial_prob

    rule forward_t0_request_emission_prob (state == FORWARD_INIT && time_step == 0 && isValid(file_read_data));
        viterbi_probs[0][j] <= unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        Bit#(10) emission_addr = zeroExtend(j) * zeroExtend(num_observations) + truncate(current_observation) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: B, address: emission_addr};
        state <= FORWARD_COMPUTE;
    endrule 

    rule forward_t0_compute_and_store (state == FORWARD_COMPUTE && time_step == 0 && isValid(file_read_data));
        viterbi_probs[0][j] <= adder_module.getAddition(viterbi_probs[0][j], unpack(fromMaybe(?, file_read_data)));
        file_read_data <= tagged Invalid;
        scratchpad_req <= tagged Valid ScratchpadWriteRequest{address: zeroExtend(j), value: 0};

        if (j + 1 >= num_states)
        begin
            j <= 0;
            time_step <= 1;
            state <= READ_INPUT;
        end
        else
        begin
            j <= j + 1;
            state <= FORWARD_INIT;
        end
    endrule : forward_t0_compute_and_store

    // Forward pass - Time steps t > 0
    rule forward_t_request_transition_prob (state == FORWARD_INIT && time_step > 0 && !isValid(file_read_data));
        let buffer_idx;
        let prob_buffer;
        if (time_step[0] == 0)
        begin
            buffer_idx = 'b0;
            prob_buffer = 'b1;
        end
        else
        begin
            buffer_idx = 'b1;
            prob_buffer = 'b0;
        end
        Bit#(10) trans_addr = (zeroExtend(i) + 1) * zeroExtend(num_states) + zeroExtend(j);
        file_read_req <= tagged Valid FileReadRequest{filetype: A, address: trans_addr};
        file_read_data <= tagged Invalid;
    endrule : forward_t_request_transition_prob
    
    rule forward_t_compute_max_probability (state == FORWARD_INIT && time_step > 0 && isValid(file_read_data));
        let transition_prob = unpack(fromMaybe(?, file_read_data));
        let candidate_prob = adder_module.getAddition(viterbi_probs[~time_step[0]][i], transition_prob);
        file_read_data <= tagged Invalid;
        
        if (i == 0 || isGreaterThan(candidate_prob, max_prob))
        begin
            max_prob <= candidate_prob;
            best_prev_state <= i;
        end

        state <= FORWARD_COMPUTE;
    endrule : forward_t_compute_max_probability

    rule forward_t_continue_search (state == FORWARD_COMPUTE && time_step > 0 && i + 1 < num_states);
        i <= i + 1;
        state <= FORWARD_INIT;
    endrule : forward_t_continue_search

    rule forward_t_request_emission (state == FORWARD_COMPUTE && time_step > 0 && i + 1 >= num_states && !isValid(file_read_data));
        Bit#(10) emission_addr = zeroExtend(j) * zeroExtend(num_observations) + truncate(current_observation) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: B, address: emission_addr};
        file_read_data <= tagged Invalid;
    endrule : forward_t_request_emission

    rule forward_t_finalize_state (state == FORWARD_COMPUTE && time_step > 0 && i + 1 >= num_states && isValid(file_read_data));
        let emission_prob = unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        
        let current_buffer = time_step[0];
        viterbi_probs[current_buffer][j] <= adder_module.getAddition(max_prob, emission_prob);
        
        Bit#(10) backtrack_addr = zeroExtend(time_step) * `MAX_TIME_STEPS + zeroExtend(j);
        scratchpad_req <= tagged Valid ScratchpadWriteRequest{address: backtrack_addr, value: zeroExtend(best_prev_state + 1)};
        
        let next_j = j + 1;
        let next_time = time_step + 1;
        i <= 0;

        if (next_j >= num_states)
        begin
            j <= 0;
                time_step <= next_time;
                state <= READ_INPUT;
        end
        else
        begin
            j <= next_j;
            state <= FORWARD_INIT;
        end
    endrule : forward_t_finalize_state

    // Backtracking preparation - find best final state
    rule prepare_backtrack (state == PRE_BACKTRACK);
        let prob_buffer = time_step[0];
        let current_prob = viterbi_probs[prob_buffer][i];
        let current_best = best_prev_state;

        if (i == 0 || isGreaterThan(current_prob, max_prob))
        begin
            max_prob <= current_prob;
            best_prev_state <= i;
            current_best = i;
        end

        if (i + 1 >= num_states)
        begin
            max_time_step <= time_step + 1;
            optimal_path[time_step] <= current_best + 1;
            i <= 0;
            time_step <= time_step - 1;
            state <= BACKTRACK;
        end
        else
            i <= i + 1;
    endrule : prepare_backtrack

    // Backtracking - recover optimal path
    rule backtrack_request_path (state == BACKTRACK && !isValid(file_read_data));
        Bit#(10) backtrack_addr = (zeroExtend(time_step) + 1) * `MAX_TIME_STEPS + zeroExtend(optimal_path[time_step + 1]) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: M, address: backtrack_addr};
        file_read_data <= tagged Invalid;
    endrule : backtrack_request_path

    rule backtrack_store_path (state == BACKTRACK && isValid(file_read_data));
        optimal_path[time_step] <= truncate(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;

        if (0 >= time_step)
        begin
            time_step <= 0;
            state <= OUTPUT_PATH;
        end
        else
            time_step <= time_step - 1;
    endrule : backtrack_store_path

    // Output optimal path
    rule output_path_states (state == OUTPUT_PATH && time_step < max_time_step && !isValid(output_data));
        Bit#(32) padded_state = zeroExtend(optimal_path[time_step]);
        output_data <= tagged Valid padded_state;
        time_step <= time_step + 1;
    endrule : output_path_states

    rule output_max_probability (state == OUTPUT_PATH && time_step >= max_time_step && !isValid(output_data));
        output_data <= tagged Valid pack(max_prob);
        time_step <= 0;
        j <= 1;
        state <= READ_INPUT;
    endrule : output_max_probability

    rule finish_execution (state == FINISH && !isValid(output_data));
        output_data <= tagged Valid 'b0;
        state <= IDLE;
    endrule : finish_execution

    method Action start (Bit#(`STATE_BITS) num_states_, Bit#(`OBS_BITS) num_observations_);
        if (state == IDLE)
        begin
            num_states <= num_states_;
            num_observations <= num_observations_;
            state <= READ_INPUT;
        end
    endmethod : start

    method Bool isDone ();
        return state == IDLE && !isValid(output_data);
    endmethod : isDone

    method Maybe#(FileReadRequest) getFileReadRequest();
        return file_read_req;
    endmethod : getFileReadRequest

    method Action setFileReadData(Bit#(32) data);
        file_read_data <= tagged Valid data;
        file_read_req <= tagged Invalid;
    endmethod : setFileReadData

    method Maybe#(Bit#(32)) getOutputData();
        return output_data;
    endmethod : getOutputData
    
    method Action clearOutputData();
        output_data <= tagged Invalid;
    endmethod : clearOutputData

    method Maybe#(ScratchpadWriteRequest) getScratchpadWriteRequest();
        return scratchpad_req;
    endmethod : getScratchpadWriteRequest

    method Action clearScratchpadRequest();
        scratchpad_req <= tagged Invalid;
    endmethod : clearScratchpadRequest

endmodule : mkViterbi

module mkViterbi_tb (Empty);
    Ifc_viterbi viterbi <- mkViterbi;
    Ifc_fileio fileio_handler <- mkFileIOHandler;

    Reg#(Bit#(2)) testbench_state <- mkReg(0);

    Reg#(Maybe#(FileReadRequest)) pending_file_req <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) pending_output <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadWriteRequest)) pending_scratchpad_req <- mkReg(tagged Invalid);

    // ✅ Separate scratchpad memory outside fileio
    RegFile#(Bit#(10), Bit#(32)) scratchpad <- mkRegFileFull;

    rule initialize_test (testbench_state == 0);
        let num_states = truncate(fileio_handler.inputPortA(N, 'b0));
        let num_observations = truncate(fileio_handler.inputPortB(N, 'b1));
        viterbi.start(num_states, num_observations);
        testbench_state <= 1;
    endrule

    // ---- File I/O ----
    rule capture_file_read_request (testbench_state == 1 && isValid(viterbi.getFileReadRequest()) && !isValid(pending_file_req));
        pending_file_req <= viterbi.getFileReadRequest();
    endrule
    
    rule service_file_read_request (testbench_state == 1 && isValid(pending_file_req));
        let request = fromMaybe(?, pending_file_req);
        let data = (request.filetype == M)
                     ? scratchpad.sub(request.address)   // ✅ Fetch from scratchpad
                     : fileio_handler.inputPortA(request.filetype, request.address);
        viterbi.setFileReadData(data);
        pending_file_req <= tagged Invalid;
    endrule

    // ---- Output ----
    rule capture_output_data (testbench_state == 1 && isValid(viterbi.getOutputData()) && !isValid(pending_output));
        pending_output <= viterbi.getOutputData();
    endrule

    rule write_output_data (testbench_state == 1 && isValid(pending_output));
        viterbi.clearOutputData();
        fileio_handler.outputPort(fromMaybe(?, pending_output));
        pending_output <= tagged Invalid;
    endrule

    // ---- Scratchpad writes ----
    rule capture_scratchpad_request (testbench_state == 1 && isValid(viterbi.getScratchpadWriteRequest()) && !isValid(pending_scratchpad_req));
        pending_scratchpad_req <= viterbi.getScratchpadWriteRequest();
    endrule

    rule service_scratchpad_request (testbench_state == 1 && isValid(pending_scratchpad_req));
        let request = fromMaybe(?, pending_scratchpad_req);
        scratchpad.upd(request.address, zeroExtend(request.value)); // ✅ store locally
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
