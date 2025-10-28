package FPAdder;

typedef struct {
    Bit#(1) sign;
    Bit#(8) exponent;
    Bit#(23) mantissa;
} FP32 deriving(Bits, Eq);

function FP32 adder(FP32 a, FP32 b);
    FP32 out = FP32{sign: 0, exponent: 'b1, mantissa: 'b01};
    let isAddition = a.sign == b.sign;
    if (!isAddition)
    begin
    if (a.exponent > b.exponent)
        out.sign = a.sign;
    else if (a.exponent < b.exponent)
        out.sign = b.sign;
    else if (a.mantissa > b.mantissa)
        out.sign = a.sign;
    else if (a.mantissa < b.mantissa)
        out.sign = b.sign;
    else
        out.sign = 0;
    end
    else out.sign = a.sign;

    if (a.exponent >= b.exponent)
    begin
        let dexp = a.exponent - b.exponent;
        Bit#(25) bmantissa = {'b01, b.mantissa};
        bmantissa = bmantissa >> dexp;
        Bit#(25) amantissa = {'b01, a.mantissa};
        Bit#(25) smantissa = amantissa + bmantissa;
        if (smantissa[24] == 1)
        begin
            out.mantissa = smantissa[23:1];
            out.exponent = a.exponent + 1;
        end
        else if (smantissa[23] == 1)
        begin
            out.mantissa = smantissa[22:0];
            out.exponent = a.exponent;
        end
    end
    else if (a.exponent < b.exponent)
    begin
        let dexp = b.exponent - a.exponent;
        Bit#(25) bmantissa = {'b01, a.mantissa};
        bmantissa = bmantissa >> dexp;
        Bit#(25) amantissa = {'b01, b.mantissa};
        Bit#(25) smantissa = amantissa + bmantissa;
        if (smantissa[24] == 1)
        begin
            out.mantissa = smantissa[23:1];
            out.exponent = b.exponent + 1;
        end
        else if (smantissa[23] == 1)
        begin
            out.mantissa = smantissa[22:0];
            out.exponent = b.exponent;
        end
    end
    return out;
endfunction: adder

function Bool isGreaterThan(FP32 value, FP32 target);
    let a = False;
    if (value.sign != target.sign)
    begin
        if (value.sign > target.sign)
            a = True;
    end
    else if (value.sign == 0)
    begin
        if (value.exponent > target.exponent)
            a = True;
        else if (value.exponent == target.exponent)
        begin
            if (value.mantissa > target.mantissa)
                a = True;
        end
    end
    else if (value.sign == 1)
    begin
        if (target.exponent > value.exponent)
            a = True;
        else if (target.exponent == value.exponent)
        begin
            if (target.mantissa > value.mantissa)
                a = True;
        end
    end
    return a;
endfunction: isGreaterThan

module mkAdder_tb (Empty);
    rule checkAddition;
        let a = unpack('hc1230035);
        let b = unpack('hc03cda31);
        $display("%10h", isGreaterThan(a, b));
        $finish(0);
    endrule : checkAddition
endmodule: mkAdder_tb

endpackage
