package viterbi_tb;

import RegFile:: *;
import viterbi:: *;
import fileio:: *;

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

endpackage : viterbi_tb