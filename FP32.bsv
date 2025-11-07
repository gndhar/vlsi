package FP32;

typedef struct {
    Bit#(1) sign;
    Bit#(8) exponent;
    Bit#(23) mantissa;
} FP32 deriving(Bits, Eq);

interface Ifc_adder;
    method FP32 getAddition(FP32 a, FP32 b);
endinterface : Ifc_adder

(* synthesize *)

module mkAdder(Ifc_adder);
    method FP32 getAddition(FP32 a, FP32 b);
        return adder(a, b);
    endmethod : getAddition
endmodule : mkAdder

function FP32 adder(FP32 a, FP32 b);
    FP32 out = FP32{sign: a.sign, exponent: 'b1, mantissa: 'b01};

    if (a.exponent >= b.exponent)
    begin
        let dexp = a.exponent - b.exponent;

        // 1.hidden + mantissa + 3 extra bits for GRS
        Bit#(27) amant = {'b1, a.mantissa, 3'b000};
        Bit#(27) bmant = {'b1, b.mantissa, 3'b000} >> dexp;

        Bit#(28) sum = zeroExtend(amant) + zeroExtend(bmant);

        // Normalize
        Bit#(27) norm;
        Bit#(8)  expn = a.exponent;
        if (sum[27] == 1) begin
            norm = sum[27:1];          // shift right by 1
            expn = a.exponent + 1;
        end else begin
            norm = sum[26:0];
        end

        // Extract mantissa & GRS
        Bit#(23) mant_main = norm[25:3];
        Bool  guard = unpack(norm[2]);
        Bool  roundb = unpack(norm[1]);
        Bool  sticky = unpack(|norm[0]);

        // Round to nearest even
        Bit#(25) mant_ext = zeroExtend(mant_main);
        if (guard && (roundb || sticky || unpack(mant_main[0])))
            mant_ext = mant_ext + 1;

        // Check overflow from rounding
        if (mant_ext[23] == 1 && mant_ext[24] == 1) begin
            out.mantissa = mant_ext[23:1];
            out.exponent = expn + 1;
        end else begin
            out.mantissa = mant_ext[22:0];
            out.exponent = expn;
        end

        out.sign = a.sign;
    end
    else
    begin
        let dexp = b.exponent - a.exponent;

        Bit#(27) amant = {'b1, a.mantissa, 3'b000} >> dexp;
        Bit#(27) bmant = {'b1, b.mantissa, 3'b000};

        Bit#(28) sum = zeroExtend(amant) + zeroExtend(bmant);

        Bit#(27) norm;
        Bit#(8)  expn = b.exponent;
        if (sum[27] == 1) begin
            norm = sum[27:1];
            expn = b.exponent + 1;
        end else begin
            norm = sum[26:0];
        end

        Bit#(23) mant_main = norm[25:3];
        Bool  guard = unpack(norm[2]);
        Bool  roundb = unpack(norm[1]);
        Bool  sticky = unpack(|norm[0]);

        Bit#(25) mant_ext = zeroExtend(mant_main);
        if (guard && (roundb || sticky || unpack(mant_main[0])))
            mant_ext = mant_ext + 1;

        if (mant_ext[23] == 1 && mant_ext[24] == 1) begin
            out.mantissa = mant_ext[23:1];
            out.exponent = expn + 1;
        end else begin
            out.mantissa = mant_ext[22:0];
            out.exponent = expn;
        end

        out.sign = b.sign;
    end
   
    return out;
endfunction: adder


interface Ifc_greater;
    method Bool isGreater(FP32 value, FP32 target);
endinterface : Ifc_greater

module mkGreater(Ifc_greater);
    method Bool isGreater(FP32 value, FP32 target);
        return isGreaterThan(value, target);
    endmethod : isGreater
endmodule : mkGreater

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

endpackage : FP32
