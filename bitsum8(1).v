`include "inc4.v"

module bitsum8 (
    input [7:0] in,
    output [3:0] out
);
    wire [3:0] a, b, c, d, e, f, g;
    inc4 i0(in[0], 4'b0000, a);
    inc4 i1(in[1], a, b);
    inc4 i2(in[2], b, c);
    inc4 i3(in[3], c, d);
    inc4 i4(in[4], d, e);
    inc4 i5(in[5], e, f);
    inc4 i6(in[6], f, g);
    inc4 i7(in[7], g, out);
endmodule