package fileio;

import RegFile :: *;

module mkFileReader (Empty);
    RegFile#(Bit#(32), Bit#(32)) readFile <- mkRegFileFullLoad("./test-cases/small/N_small.dat");
    Reg#(Bit#(32)) readAddr               <- mkReg(0);

    rule readData (readAddr < 2);
        $display("%h", readFile.sub(readAddr));
        readAddr <= readAddr + 1;
    endrule : readData

    rule endExec (readAddr >= 2);
        $finish(0);
    endrule : endExec
    
endmodule : mkFileReader

endpackage : fileio