package basic;

import Vector :: *;
import FP32 :: *;
import fileio:: *;
import RegFile:: *;

`define MAX_STATES     32
`define STATE_BITS     5
`define OBS_BITS       10
`define TIME_BITS      5

typedef enum {
    IDLE, 
    READ_INPUT, 
    PROCESS_INPUT,
    
    // Forward pass t=0
    FWD_T0_REQ_INIT, 
    FWD_T0_WAIT_INIT,
    FWD_T0_REQ_EMIT, 
    FWD_T0_WAIT_EMIT,
    FWD_T0_ADD_START,
    FWD_T0_ADD_WAIT,
    FWD_T0_STORE,
    
    // Forward pass t>0
    FWD_T_REQ_TRANS, 
    FWD_T_WAIT_TRANS,
    FWD_T_ADD_START,
    FWD_T_ADD_WAIT,
    FWD_T_CHECK_MAX,
    FWD_T_REQ_EMIT, 
    FWD_T_WAIT_EMIT,
    FWD_T_ADD_EMIT_START,
    FWD_T_ADD_EMIT_WAIT,
    FWD_T_STORE,
    
    // Backtracking
    PRE_BACKTRACK,
    PRE_BT_READ_PROB,
    PRE_BT_CHECK,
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

typedef enum {BT_MEM, PATH_MEM, PROB_MEM} MEMTYPE deriving (Bits, Eq);

typedef struct {
    FILETYPE filetype;
    Bit#(10) address;
} FileReadRequest deriving (Bits, Eq);

typedef struct {
    MEMTYPE mem_type;
    Bit#(10) address;
    Bit#(6) value;
} ScratchpadWrite6 deriving (Bits, Eq);

typedef struct {
    MEMTYPE mem_type;
    Bit#(6) address;
    Bit#(32) value;
} ScratchpadWrite32 deriving (Bits, Eq);

typedef union tagged {
    ScratchpadWrite6 Write6;
    ScratchpadWrite32 Write32;
} ScratchpadWriteRequest deriving (Bits, Eq);

typedef struct {
    MEMTYPE mem_type;
    Bit#(10) address;
} ScratchpadRead10 deriving (Bits, Eq);

typedef struct {
    MEMTYPE mem_type;
    Bit#(6) address;
} ScratchpadRead6 deriving (Bits, Eq);

typedef union tagged {
    ScratchpadRead10 Read10;
    ScratchpadRead6 Read6;
} ScratchpadReadRequest deriving (Bits, Eq);

interface Ifc_viterbi;
    method Bool      isDone();
    method Action    start(Bit#(`STATE_BITS) num_states, Bit#(`OBS_BITS) num_observations);
    method Maybe#(FileReadRequest) getFileReadRequest();
    method Action setFileReadData(Bit#(32) data);
    method Maybe#(Bit#(32)) getOutputData();
    method Action clearOutputData();
    method Maybe#(ScratchpadWriteRequest) getScratchpadWriteRequest();
    method Action clearScratchpadRequest();
    method Maybe#(ScratchpadReadRequest) getScratchpadReadRequest();
    method Action setScratchpadReadData(Bit#(32) data);
endinterface : Ifc_viterbi

(* synthesize *)
module mkViterbi (Ifc_viterbi);
    Reg#(Maybe#(FileReadRequest)) file_read_req          <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) file_read_data                <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) output_data                   <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadWriteRequest)) scratchpad_req  <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadReadRequest)) scratchpad_read_req <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) scratchpad_read_data          <- mkReg(tagged Invalid);
    
    Reg#(Bit#(`STATE_BITS)) num_states                   <- mkRegU;
    Reg#(Bit#(`OBS_BITS)) num_observations               <- mkRegU;
    Reg#(Bit#(10)) input_position                        <- mkReg(0);
    Reg#(Bit#(32)) current_observation                   <- mkRegU;
    
    Reg#(ViterbiState) state                             <- mkReg(IDLE);
    Reg#(Bit#(`TIME_BITS)) time_step                     <- mkReg(0);
    Reg#(Bit#(`TIME_BITS)) max_time_step                 <- mkReg(0);
    Reg#(Bit#(`STATE_BITS)) i                            <- mkReg(0);
    Reg#(Bit#(`STATE_BITS)) j                            <- mkReg(0);
    
    Reg#(FP32) max_prob                                  <- mkRegU;
    Reg#(Bit#(`STATE_BITS)) best_prev_state              <- mkRegU;
    Reg#(FP32) temp_prob                                 <- mkRegU;
    Reg#(FP32) emission_prob_reg                         <- mkRegU;
    
    Ifc_adder adder_module                               <- mkAdder;

    // Read Input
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

    // Forward Pass: t = 0
    rule forward_t0_request_initial_prob (state == FWD_T0_REQ_INIT);
        file_read_req <= tagged Valid FileReadRequest{filetype: A, address: zeroExtend(j)};
        state <= FWD_T0_WAIT_INIT;
    endrule

    rule forward_t0_wait_initial_prob (state == FWD_T0_WAIT_INIT && isValid(file_read_data));
        temp_prob <= unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        state <= FWD_T0_REQ_EMIT;
    endrule

    rule forward_t0_request_emission_prob (state == FWD_T0_REQ_EMIT);
        Bit#(10) emission_addr = zeroExtend(j) * zeroExtend(num_observations) + truncate(current_observation) - 1;
        file_read_req <= tagged Valid FileReadRequest{filetype: B, address: emission_addr};
        state <= FWD_T0_WAIT_EMIT;
    endrule

    rule forward_t0_wait_emission_prob (state == FWD_T0_WAIT_EMIT && isValid(file_read_data));
        emission_prob_reg <= unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        state <= FWD_T0_ADD_START;
    endrule

    rule forward_t0_addition_start (state == FWD_T0_ADD_START);
        adder_module.start(temp_prob, emission_prob_reg);
        state <= FWD_T0_ADD_WAIT;
    endrule

    rule forward_t0_addition_wait (state == FWD_T0_ADD_WAIT && !isValid(scratchpad_req));
        let result_prob <- adder_module.getResult();
        
        Bit#(6) prob_addr = {1'b0, j};
        scratchpad_req <= tagged Valid (tagged Write32 ScratchpadWrite32{mem_type: PROB_MEM, address: prob_addr, value: pack(result_prob)});
        
        state <= FWD_T0_STORE;
    endrule

    rule forward_t0_store (state == FWD_T0_STORE && !isValid(scratchpad_req));
        scratchpad_req <= tagged Valid (tagged Write6 ScratchpadWrite6{mem_type: BT_MEM, address: zeroExtend(j), value: 0});
        
        if (j + 1 >= num_states) begin
            j <= 0;
            time_step <= 1;
            state <= READ_INPUT;
        end else begin
            j <= j + 1;
            state <= FWD_T0_REQ_INIT;
        end
    endrule

    // Forward Pass: t > 0
    rule forward_t_request_transition_prob (state == FWD_T_REQ_TRANS && !isValid(scratchpad_read_req));
        Bit#(6) prev_prob_addr = {~time_step[0], i};
        scratchpad_read_req <= tagged Valid (tagged Read6 ScratchpadRead6{mem_type: PROB_MEM, address: prev_prob_addr});
        state <= FWD_T_WAIT_TRANS;
    endrule

    rule forward_t_wait_transition_prob (state == FWD_T_WAIT_TRANS && isValid(scratchpad_read_data) && !isValid(file_read_req));
        temp_prob <= unpack(fromMaybe(?, scratchpad_read_data));
        scratchpad_read_data <= tagged Invalid;
        
        Bit#(10) trans_addr = (zeroExtend(i) + 1) * zeroExtend(num_states) + zeroExtend(j);
        file_read_req <= tagged Valid FileReadRequest{filetype: A, address: trans_addr};
        state <= FWD_T_ADD_START;
    endrule

    rule forward_t_addition_start (state == FWD_T_ADD_START && isValid(file_read_data));
        let transition_prob = unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        adder_module.start(temp_prob, transition_prob);
        state <= FWD_T_ADD_WAIT;
    endrule

    rule forward_t_addition_wait (state == FWD_T_ADD_WAIT);
        let candidate_prob <- adder_module.getResult();
        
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
        emission_prob_reg <= unpack(fromMaybe(?, file_read_data));
        file_read_data <= tagged Invalid;
        state <= FWD_T_ADD_EMIT_START;
    endrule

    rule forward_t_emission_addition_start (state == FWD_T_ADD_EMIT_START);
        adder_module.start(max_prob, emission_prob_reg);
        state <= FWD_T_ADD_EMIT_WAIT;
    endrule

    rule forward_t_emission_addition_wait (state == FWD_T_ADD_EMIT_WAIT && !isValid(scratchpad_req));
        let result_prob <- adder_module.getResult();
        
        Bit#(6) prob_addr = {time_step[0], j};
        scratchpad_req <= tagged Valid (tagged Write32 ScratchpadWrite32{mem_type: PROB_MEM, address: prob_addr, value: pack(result_prob)});
        
        state <= FWD_T_STORE;
    endrule

    rule forward_t_store (state == FWD_T_STORE && !isValid(scratchpad_req));
        Bit#(10) backtrack_addr = zeroExtend(time_step) * zeroExtend(num_states) + zeroExtend(j);
        scratchpad_req <= tagged Valid (tagged Write6 ScratchpadWrite6{mem_type: BT_MEM, address: backtrack_addr, value: zeroExtend(best_prev_state + 1)});
        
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

    // Backtracking
    rule prepare_backtrack (state == PRE_BACKTRACK && !isValid(scratchpad_read_req));
        Bit#(6) prob_addr = {time_step[0], i};
        scratchpad_read_req <= tagged Valid (tagged Read6 ScratchpadRead6{mem_type: PROB_MEM, address: prob_addr});
        state <= PRE_BT_READ_PROB;
    endrule

    rule prepare_backtrack_read_prob (state == PRE_BT_READ_PROB && isValid(scratchpad_read_data));
        let current_prob = unpack(fromMaybe(?, scratchpad_read_data));
        scratchpad_read_data <= tagged Invalid;
        
        if (i == 0 || isGreaterThan(current_prob, max_prob)) begin
            max_prob <= current_prob;
            best_prev_state <= i;
        end
        
        state <= PRE_BT_CHECK;
    endrule

    rule prepare_backtrack_check (state == PRE_BT_CHECK && !isValid(scratchpad_req));
        if (i + 1 >= num_states) begin
            max_time_step <= time_step + 1;
            scratchpad_req <= tagged Valid (tagged Write6 ScratchpadWrite6{mem_type: PATH_MEM, address: zeroExtend(time_step), value: zeroExtend(best_prev_state + 1)});
            i <= 0;
            if (time_step == 0) begin
                state <= OUTPUT_REQ_STATE;
            end
            else begin
            time_step <= time_step - 1;
            state <= BT_REQ_PATH_DATA;
            end
        end else begin
            i <= i + 1;
            state <= PRE_BACKTRACK;
        end
    endrule

    rule backtrack_request_path_data (state == BT_REQ_PATH_DATA && !isValid(scratchpad_req) && !isValid(scratchpad_read_req));
        scratchpad_read_req <= tagged Valid (tagged Read6 ScratchpadRead6{mem_type: PATH_MEM, address: zeroExtend(time_step) + 1});
        state <= BT_WAIT_PATH_DATA;
    endrule

    rule backtrack_wait_path_data (state == BT_WAIT_PATH_DATA && isValid(scratchpad_read_data) && !isValid(scratchpad_read_req));
        Bit#(10) backtrack_addr = (zeroExtend(time_step) + 1) * zeroExtend(num_states) + truncate(fromMaybe(?, scratchpad_read_data)) - 1;
        scratchpad_read_req <= tagged Valid (tagged Read10 ScratchpadRead10{mem_type: BT_MEM, address: backtrack_addr});
        scratchpad_read_data <= tagged Invalid;
        state <= BT_REQ_BACKTRACK;
    endrule

    rule backtrack_wait_backtrack (state == BT_REQ_BACKTRACK && isValid(scratchpad_read_data) && !isValid(scratchpad_req));
        scratchpad_req <= tagged Valid (tagged Write6 ScratchpadWrite6{mem_type: PATH_MEM, address: zeroExtend(time_step), value: truncate(fromMaybe(?, scratchpad_read_data))});
        scratchpad_read_data <= tagged Invalid;
        state <= BT_STORE;
    endrule

    rule backtrack_store_path (state == BT_STORE && !isValid(scratchpad_req));
        if (time_step == 0) begin
            time_step <= 0;
            state <= OUTPUT_REQ_STATE;
        end else begin
            time_step <= time_step - 1;
            state <= BT_REQ_PATH_DATA;
        end
    endrule

    // Output
    rule output_request_state (state == OUTPUT_REQ_STATE && time_step < max_time_step && !isValid(scratchpad_read_req));
        scratchpad_read_req <= tagged Valid (tagged Read6 ScratchpadRead6{mem_type: PATH_MEM, address: zeroExtend(time_step)});
        state <= OUTPUT_WAIT_STATE;
    endrule

    rule output_wait_state (state == OUTPUT_WAIT_STATE && isValid(scratchpad_read_data));
        Bit#(32) padded_state = fromMaybe(?, scratchpad_read_data);
        scratchpad_read_data <= tagged Invalid;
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

    // Methods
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

    method Maybe#(ScratchpadReadRequest) getScratchpadReadRequest();
        return scratchpad_read_req;
    endmethod

    method Action setScratchpadReadData(Bit#(32) data);
        scratchpad_read_data <= tagged Valid data;
        scratchpad_read_req <= tagged Invalid;
    endmethod

endmodule : mkViterbi

module mkViterbi_tb (Empty);
    Ifc_viterbi viterbi <- mkViterbi;
    Ifc_fileio fileio_handler <- mkFileIOHandler;

    Reg#(Bit#(2)) testbench_state <- mkReg(0);
    Reg#(Maybe#(FileReadRequest)) pending_file_req <- mkReg(tagged Invalid);
    Reg#(Maybe#(Bit#(32))) pending_output <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadWriteRequest)) pending_scratchpad_req <- mkReg(tagged Invalid);
    Reg#(Maybe#(ScratchpadReadRequest)) pending_scratchpad_read_req <- mkReg(tagged Invalid);

    RegFile#(Bit#(10), Bit#(6)) scratchpad <- mkRegFileFull;
    RegFile#(Bit#(10), Bit#(6)) scratchpad_path <- mkRegFileFull;
    RegFile#(Bit#(6), Bit#(32)) scratchpad_probs <- mkRegFileFull;
    
    Reg#(Bool) initialized <- mkReg(False);
    Reg#(Bit#(10)) init_addr <- mkReg(0);
    
    rule initialize_scratchpads (!initialized);
        scratchpad.upd(init_addr, 0);
        scratchpad_path.upd(init_addr, 0);
        if (init_addr < 64)
            scratchpad_probs.upd(truncate(init_addr), 0);
        
        if (init_addr == 1023) begin
            initialized <= True;
            init_addr <= 0;
        end else
            init_addr <= init_addr + 1;
    endrule

    rule initialize_test (testbench_state == 0 && initialized);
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
        Bit#(32) data = fileio_handler.inputPortA(request.filetype, request.address);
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

    rule capture_scratchpad_request (testbench_state == 1 && isValid(viterbi.getScratchpadWriteRequest()) && !isValid(pending_scratchpad_req) && !isValid(pending_scratchpad_read_req));
        pending_scratchpad_req <= viterbi.getScratchpadWriteRequest();
    endrule

    rule service_scratchpad_request (testbench_state == 1 && isValid(pending_scratchpad_req) && !isValid(pending_scratchpad_read_req));
        let request = fromMaybe(?, pending_scratchpad_req);
        case (request) matches
            tagged Write6 .wr: begin
                if (wr.mem_type == BT_MEM) 
                    scratchpad.upd(wr.address, wr.value);
                else if (wr.mem_type == PATH_MEM)
                    scratchpad_path.upd(wr.address, wr.value);
            end
            tagged Write32 .wr: begin
                if (wr.mem_type == PROB_MEM)
                    scratchpad_probs.upd(wr.address, wr.value);
            end
        endcase
        viterbi.clearScratchpadRequest();
        pending_scratchpad_req <= tagged Invalid;
    endrule

    rule capture_scratchpad_read_request (testbench_state == 1 && isValid(viterbi.getScratchpadReadRequest()) && !isValid(pending_scratchpad_read_req) && !isValid(pending_scratchpad_req));
        pending_scratchpad_read_req <= viterbi.getScratchpadReadRequest();
    endrule

    rule service_scratchpad_read_request (testbench_state == 1 && isValid(pending_scratchpad_read_req) && !isValid(pending_scratchpad_req));
        let request = fromMaybe(?, pending_scratchpad_read_req);
        Bit#(32) data = 0;
        case (request) matches
            tagged Read10 .rd: begin
                if (rd.mem_type == BT_MEM)
                    data = zeroExtend(scratchpad.sub(rd.address));
                else if (rd.mem_type == PATH_MEM)
                    data = zeroExtend(scratchpad_path.sub(rd.address));
            end
            tagged Read6 .rd: begin
                if (rd.mem_type == PROB_MEM)
                    data = scratchpad_probs.sub(rd.address);
                else if (rd.mem_type == PATH_MEM)
                    data = zeroExtend(scratchpad_path.sub(zeroExtend(rd.address)));
            end
        endcase
        viterbi.setScratchpadReadData(data);
        pending_scratchpad_read_req <= tagged Invalid;
    endrule

    rule wait_for_completion (testbench_state == 1 && viterbi.isDone());
        testbench_state <= 2;
    endrule

    rule finish_testbench (testbench_state == 2);
        $finish(0);
    endrule
endmodule : mkViterbi_tb

endpackage : basic