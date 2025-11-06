package DualReadMem;

import RegFile :: *;
import Vector  :: *;

interface DualReadFile#(type addr_t, type data_t);
    method data_t read1(addr_t addr);
    method data_t read2(addr_t addr);
endinterface

(* synthesize *)
module mkDualReadFile#(String filename)
                    (DualReadFile#(Bit#(32), Bit#(32)));

    RegFile#(Bit#(32), Bit#(32)) memA <- mkRegFileFullLoad(filename);
    RegFile#(Bit#(32), Bit#(32)) memB <- mkRegFileFullLoad(filename);

    method Bit#(32) read1(Bit#(32) addr);
        return memA.sub(addr);
    endmethod

    method Bit#(32) read2(Bit#(32) addr);
        return memB.sub(addr);
    endmethod

endmodule

endpackage : DualReadMem
