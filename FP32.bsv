package FP32;

typedef struct {
    Bit#(1) sign;
    Bit#(8) exponent;
    Bit#(23) mantissa;
} FP32 deriving(Bits, Eq);

// Multi-cycle adder interface for negative values only
interface Ifc_adder;
    method Action start(FP32 a, FP32 b);
    method ActionValue#(FP32) getResult();
endinterface : Ifc_adder

typedef enum {IDLE, ALIGN, ADD, NORMALIZE, ROUND, DONE} AdderState deriving(Bits, Eq);

(* synthesize *)
module mkAdder(Ifc_adder);
    Reg#(AdderState) state <- mkReg(IDLE);
    Reg#(FP32) operand_a <- mkRegU;
    Reg#(FP32) operand_b <- mkRegU;
    Reg#(Bit#(27)) aligned_a <- mkRegU;
    Reg#(Bit#(27)) aligned_b <- mkRegU;
    Reg#(Bit#(28)) sum_result <- mkRegU;
    Reg#(Bit#(27)) normalized <- mkRegU;
    Reg#(Bit#(8)) exp_result <- mkRegU;
    Reg#(Bit#(1)) sign_result <- mkRegU;
    Reg#(FP32) final_result <- mkRegU;
    
    rule doAlign (state == ALIGN);
        if (operand_a.exponent >= operand_b.exponent) begin
            let dexp = operand_a.exponent - operand_b.exponent;
            aligned_a <= {'b1, operand_a.mantissa, 3'b000};
            aligned_b <= {'b1, operand_b.mantissa, 3'b000} >> dexp;
            exp_result <= operand_a.exponent;
            sign_result <= operand_a.sign;
        end else begin
            let dexp = operand_b.exponent - operand_a.exponent;
            aligned_a <= {'b1, operand_a.mantissa, 3'b000} >> dexp;
            aligned_b <= {'b1, operand_b.mantissa, 3'b000};
            exp_result <= operand_b.exponent;
            sign_result <= operand_b.sign;
        end
        state <= ADD;
    endrule
    
    rule doAdd (state == ADD);
        sum_result <= zeroExtend(aligned_a) + zeroExtend(aligned_b);
        state <= NORMALIZE;
    endrule
    
    rule doNormalize (state == NORMALIZE);
        if (sum_result[27] == 1) begin
            normalized <= sum_result[27:1];
            exp_result <= exp_result + 1;
        end else begin
            normalized <= sum_result[26:0];
        end
        state <= ROUND;
    endrule
    
    rule doRound (state == ROUND);
        Bit#(23) mant_main = normalized[25:3];
        Bool guard = unpack(normalized[2]);
        Bool roundb = unpack(normalized[1]);
        Bool sticky = unpack(|normalized[0]);
        
        Bit#(25) mant_ext = zeroExtend(mant_main);
        if (guard && (roundb || sticky || unpack(mant_main[0])))
            mant_ext = mant_ext + 1;
        
        FP32 result;
        if (mant_ext[23] == 1 && mant_ext[24] == 1) begin
            result.mantissa = mant_ext[23:1];
            result.exponent = exp_result + 1;
        end else begin
            result.mantissa = mant_ext[22:0];
            result.exponent = exp_result;
        end
        result.sign = sign_result;
        
        final_result <= result;
        state <= DONE;
    endrule
    
    method Action start(FP32 a, FP32 b) if (state == IDLE);
        operand_a <= a;
        operand_b <= b;
        state <= ALIGN;
    endmethod
    
    method ActionValue#(FP32) getResult() if (state == DONE);
        state <= IDLE;
        return final_result;
    endmethod
endmodule : mkAdder

// Simple comparison function for negative values only
function Bool isGreaterThan(FP32 value, FP32 target); // only negative inputs
    if ((target.exponent > value.exponent) || (target.exponent == value.exponent && target.mantissa > value.mantissa))
        return True;
    else
        return False;
endfunction: isGreaterThan

// Testbench
module mkFP32_tb (Empty);
    Ifc_adder adder <- mkAdder();
    Reg#(Bool) test_started <- mkReg(False);
    
    rule startTest (!test_started);
        let a = unpack('hc1230035);
        let b = unpack('hc03cda31);
        $display("Comparison result: %10h", isGreaterThan(a, b));
        $finish(0);
    endrule
endmodule: mkFP32_tb

endpackage : FP32