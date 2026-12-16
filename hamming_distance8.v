`include "bitsum8.v"
`include "comp4.v"

module hamming_distance8 (
    input wire [7:0] A,
    input wire [7:0] B,
    input wire [3:0] threshold,

    output wire [7:0] difference,
    output wire [3:0] distance,
    output wire equal,
    output wire within_threshold
);
    assign difference = A ^ B;
    assign equal = ~(| difference);
    bitsum8 b0(difference, distance);
    comp4 c0(distance, threshold, within_threshold);
endmodule