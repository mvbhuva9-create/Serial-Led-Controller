module maskgen(
    input wire [2:0] a,
    output wire [7:1] b
);
    assign b[1] = ~a[2] & ~a[1] &  a[0];
    assign b[2] = ~a[2] &  a[1] & ~a[0];
    assign b[3] = ~a[2] &  a[1] &  a[0];
    assign b[4] =  a[2] & ~a[1] & ~a[0];
    assign b[5] =  a[2] & ~a[1] &  a[0];
    assign b[6] =  a[2] &  a[1] & ~a[0];
    assign b[7] =  a[2] &  a[1] &  a[0];
endmodule
