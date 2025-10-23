package ieee_to_value;

typedef struct {
    Bit#(1) sign1;
    Bit#(8) exp1;
    Bit#(23) mantissa1;
    Bit#(1) sign2;
    Bit#(8) exp2;
    Bit#(23) mantissa2;
} IEEE_syntax_decode deriving(Bits, Eq);

typedef enum {SUB, END} STATE deriving(Bits, Eq, Bounded);

function IEEE_syntax_decode ieee_to_val(Bit#(32) inp1,Bit#(32) inp2);
    let sign1 = inp1[31];
    let exp1 = inp1[30:23];
    let mantissa1 = inp1[22:0];


    let sign2 = inp2[31];
    let exp2 = inp2[30:23];
    let mantissa2 = inp2[22:0];


    IEEE_syntax_decode out;
    out.sign1 = sign1;
    out.exp1 = exp1;
    out.mantissa1 = mantissa1;

    out.sign2 = sign2;
    out.exp2 = exp2;
    out.mantissa2 = mantissa2;

    return out;
endfunction: ieee_to_val   
module mkieee_to_value_tb(Empty);
    Reg#(STATE) state                                  <- mkReg(SUB);
    /*
    rule perform_fun(state == SUB);
        let sign1 = ieee_to_val('hBF317218, 'hBEB69E1A).sign1
        let exp1 = ieee_to_val('hBF317218, 'hBEB69E1A).exp1
        Bit#(24) mantissa1 = {1,ieee_to_val('hBF317218, 'hBEB69E1A).mantissa1}
    
        let sign2 = ieee_to_val('hBF317218, 'hBEB69E1A).sign2
        let exp2 = ieee_to_val('hBF317218, 'hBEB69E1A).exp2
        Bit#(24) mantissa2 = {1,ieee_to_val('hBF317218, 'hBEB69E1A).mantissa2}

        Bit#(25) mantissa_diff;

        if(sign1==sign2) begin
            let diff <= exp1 - exp2;
            if(diff >= 0) begin
                mantissa_diff <= zeroExtend(mantissa1 - mantissa2 >> diff);
            end
            else begin
                diff <= - diff;
                mantissa_diff <= zeroExtend(mantissa2 - mantissa1 >> diff);
            end
        end

        //$display("%b %b %b", ieee_to_val('hBF317218).sign, ieee_to_val('hBF317218).exp, ieee_to_val('hBF317218).mantissa);
        //$finish(0);
    endrule : perform_fun
    */

    rule checksyn (state == SUB);
        Bit#(24) mant_val1 = {1,ieee_to_val('hBF317218, 'hBEB69E1A).mantissa1};
        Bit#(24) mant_val2 = {1,ieee_to_val('hBF317218, 'hBEB69E1A).mantissa2};
        Bit#(25) mant_diff = zeroExtend(mant_val1-mant_val2);
        $display("%b %b %b %b %b %b %b", ieee_to_val('hBF317218, 'hBEB69E1A).sign1, ieee_to_val('hBF317218, 'hBEB69E1A).exp1, mant_val1,
                                         ieee_to_val('hBF317218, 'hBEB69E1A).sign2, ieee_to_val('hBF317218, 'hBEB69E1A).exp2, mant_val2, mant_diff);
        $finish(0);
    endrule : checksyn
endmodule: mkieee_to_value_tb
    

endpackage : ieee_to_value