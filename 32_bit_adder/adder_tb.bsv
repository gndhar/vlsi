import adder::*;

module mkadderTestbench();

    RCA_32bit_ifc adder <- mk32bRCA();

    rule checkAddition;
        adder.start('b11111111, 'b11111111)
        $display("%b %b", get_result.carry, get_result.sum);
        $finish(0);
    endrule : checkAddition
   
endmodule: mkadderTestbench
