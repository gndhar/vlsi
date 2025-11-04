package fileio;

import RegFile :: *;

typedef enum {N, A, B, I} FILETYPE deriving (Bits, Eq, Bounded);

interface Ifc_fileio;
    method Bit#(32) inputPortA(FILETYPE filetype, Bit#(32) offset);
    method Bit#(32) inputPortB(FILETYPE filetype, Bit#(32) offset);
    method Action   outputPort(Bit#(32) data);
endinterface : Ifc_fileio

module mkFileIOHandler (Ifc_fileio);
    RegFile#(Bit#(32), Bit#(32)) readFileN             <- mkRegFileFullLoad("./test-cases/small/N_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileA             <- mkRegFileFullLoad("./test-cases/small/A_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileB             <- mkRegFileFullLoad("./test-cases/small/B_small.dat");
    RegFile#(Bit#(32), Bit#(32)) readFileI             <- mkRegFileFullLoad("./test-cases/small/input_small.dat");
    Reg#(Bool)                   isOutputReady         <- mkReg(False);
    Reg#(File)                   outputFile            <- mkReg(InvalidFile);

    rule openFile (!isOutputReady);
        let f <- $fopen("output.dat", "w");
        if (f != InvalidFile) begin
            outputFile <= f;
            isOutputReady <= True;
            $display("Opened output.dat successfully!");
        end
        else begin
            $display("Error: Could not open output.dat");
            $finish(0);
        end
    endrule


    method Bit#(32) inputPortA (FILETYPE filetype, Bit#(32) offset);
        case (filetype)
            N:     return readFileN.sub(offset);
            A:     return readFileA.sub(offset);
            B:     return readFileB.sub(offset);
            I:     return readFileI.sub(offset);
        endcase
    endmethod : inputPortA

    method Bit#(32) inputPortB (FILETYPE filetype, Bit#(32) offset);
        case (filetype)
            N:     return readFileN.sub(offset);
            A:     return readFileA.sub(offset);
            B:     return readFileB.sub(offset);
            I:     return readFileI.sub(offset);
        endcase
    endmethod : inputPortB

    method Action outputPort (Bit#(32) data);
        $display("%08h", data);
        $fwrite(outputFile, "%08h\n", data);
    endmethod : outputPort
        
endmodule : mkFileIOHandler

endpackage : fileio