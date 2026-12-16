`include "hadd.v"

module inc4 (
    input yes,
    input [3:0] in,
    output [3:0] out
);
    wire [3:0] c;
    hadd h0(in[0], yes, out[0], c[0]),
         h1(in[1], c[0], out[1], c[1]),
         h2(in[2], c[1], out[2], c[2]),
         h3(in[3], c[2], out[3], c[3]);
endmodule