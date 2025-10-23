package adder;

import DReg :: *;

typedef struct {
    Bit#(1) carry;
    Bit#(32) sum;
} AdderResult deriving(Bits, Eq);

interface RCA_32bit_ifc;
    method Action start (Bit#(32) a, Bit#(32) b);
    method AdderResult get_result();
endinterface : RCA_32bit_ifc

(*synthesize*)

module mk32bRCA(RCA_32bit_ifc);
    Reg#(Bit#(32)) rg_inp1  <-mkReg(0);
    Reg#(Bit#(32)) rg_inp2  <-mkReg(0);
    Reg#(Bool) rg_inp_valid  <-mkDReg(False);
    Reg#(AdderResult) rg_out <-mkReg(AdderResult{carry : 0,
                                                 sum : 0});
    Reg#(Bool) rg_out_valid  <-mkDReg(False);
    

    function AdderResult rca (Bit#(32) a, Bit#(32) b, Bit#(1) cin);
        Bit#(32) sum;
        Bit#(33) carry = '0;
        carry[0] = cin;

        for(Integer i = 0; i < 32; i = i + 1) begin
            sum[i] = a[i] ^ b[i];
            carry[i + 1] = a[i] & b[i] | carry[i] & (a[i] ^ b[i]);
        end

        AdderResult out;
        out.sum = sum;
        out.carry = carry[32];

        return out;
    endfunction: rca

    rule rl_rca (rg_inp_valid);
        rg_out <= rca (rg_inp1, rg_inp2, 1'b0);
        rg_out_valid <= True;
    endrule : rl_rca 

    method Action start (Bit#(32) a, Bit#(32) b);
        rg_inp1 <= a;
        rg_inp2 <= b;
        rg_inp_valid <= True;
    endmethod : start

    method AdderResult get_result() if(rg_out_valid);
        return rg_out;
    endmethod : get_result
endmodule : mk32bRCA

endpackage : adder