package FPAdder;

typedef struct {
    Bit#(1) carry;
    Bit#(1) sum;
} AdderResult deriving(Bits, Eq);

function AdderResult adder(Bit#(1) a, Bit#(1) b);
    let sum = a ^ b;
    let carry = a & b;
    AdderResult out;
    out.sum = sum;
    out.carry = carry;

    return out;
endfunction: adder

module mkAdder_tb (Empty);
    rule checkAddition;
        $display("%b %b", adder('b1, 'b0).carry, adder('b1, 'b0).sum);
        $finish(0);
    endrule : checkAddition
endmodule: mkAdder_tb

endpackage