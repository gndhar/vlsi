package fileio;

import RegFile :: *;

// `define N_FILENAME "./test-cases/small/N_small.dat"
// `define A_FILENAME "./test-cases/small/A_small.dat"
// `define B_FILENAME "./test-cases/small/B_small.dat"
// `define I_FILENAME "./test-cases/small/input_small.dat"

typedef enum {N, A, B, I, M} FILETYPE deriving (Bits, Eq, Bounded);

interface Ifc_fileio;
    method Bit#(32) inputPortA(FILETYPE filetype, Bit#(10) offset);
    method Bit#(32) inputPortB(FILETYPE filetype, Bit#(10) offset);
    method Action   outputPort(Bit#(32) data);
    method Action   memWrite  (Bit#(10) location, Bit#(32) data);
endinterface : Ifc_fileio

module mkFileIOHandler (Ifc_fileio);
    RegFile#(Bit#(10), Bit#(32)) readFileN     <- mkRegFileFullLoad(`N_FILENAME);
    RegFile#(Bit#(10), Bit#(32)) readFileA     <- mkRegFileFullLoad(`A_FILENAME);
    RegFile#(Bit#(10), Bit#(32)) readFileB     <- mkRegFileFullLoad(`B_FILENAME);
    RegFile#(Bit#(10), Bit#(32)) readFileI     <- mkRegFileFullLoad(`I_FILENAME);
    RegFile#(Bit#(10), Bit#(32)) scratchpad    <- mkRegFileFull;
    Reg#(Bool)                   isOutputReady <- mkReg(False);
    Reg#(File)                   outputFile    <- mkReg(InvalidFile);

    rule openFile (!isOutputReady);
        let f <- $fopen(`O_FILENAME, "w");
        if (f != InvalidFile) begin
            outputFile <= f;
            isOutputReady <= True;
            $display("Success: Opened file: %s", `O_FILENAME);
        end
        else begin
            $display("Error: Could not open file: %s", `O_FILENAME);
            $finish(0);
        end
    endrule


    method Bit#(32) inputPortA (FILETYPE filetype, Bit#(10) offset);
        case (filetype)
            N:     return readFileN.sub(offset);
            A:     return readFileA.sub(offset);
            B:     return readFileB.sub(offset);
            I:     return readFileI.sub(offset);
            M:     return scratchpad.sub(offset);
        endcase
    endmethod : inputPortA

    method Bit#(32) inputPortB (FILETYPE filetype, Bit#(10) offset);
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

    method Action   memWrite  (Bit#(10) location, Bit#(32) data);
        scratchpad.upd(location, data);
    endmethod : memWrite
        
endmodule : mkFileIOHandler

endpackage : fileio