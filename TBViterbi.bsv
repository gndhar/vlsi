package TbViterbi;

import basic :: *;
import StmtFSM :: *;

(* synthesize *)
module mkTbViterbi(Empty);

    String n_file     = "./test-cases/small/N_small.dat";
    String a_file     = "./test-cases/small/A_small.dat";
    String b_file     = "./test-cases/small/B_small.dat";
    String input_file = "./test-cases/small/input_small.dat";

    ViterbiIfc dut <- mkViterbi(n_file, a_file, b_file, input_file);

    // Open output file
    Integer fd <- mkReg(0);

    rule openFile (fd == 0);
        fd <= $fopen("viterbi_out.txt", "w");
        $display("Opened viterbi_out.txt for output");
    endrule

    // Keep reading outputs
    rule read_outputs (fd != 0);
        let val <- dut.getOutput();
        $fdisplay(fd, "%08h", val);

        if (dut.done()) begin
            $display("Computation finished.");
            $fclose(fd);
            $finish(0);
        end
    endrule

endmodule : mkTbViterbi

endpackage : TbViterbi
