module comp4(
    input [3:0] A,
    input [3:0] B,
    output le
);
    wire [3:0] x;
    assign x = ~A ^ B;
    assign le = ~A[3] & B[3] |
                ~A[2] & B[2] & x[3] |
                ~A[1] & B[1] & x[3] & x[2] |
                ~A[0] & B[0] & x[3] & x[2] & x[1] |
                & x;
endmodule