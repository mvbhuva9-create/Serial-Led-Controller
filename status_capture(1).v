// Created in: Lab 6d
// Three status flip-flops (at most one is 1): classification of the last
// completed frame.
//   edge with frame_error = 1 : rejected
//   edge with word_valid  = 1 : no_error -> ok, single_error_corrected ->
//                               corrected, double_error_detected -> rejected
//   any other edge            : unchanged;  reset clears all three
// The decoder status flags are mutually exclusive, so at most one bit is set.
// An unsupported command in a correct frame is shown as "no codeword error".
`ifndef STATUS_CAPTURE_V
`define STATUS_CAPTURE_V

module status_capture (
    input  wire clk, reset,
    input  wire word_valid, frame_error,
    input  wire no_error, single_error_corrected, double_error_detected,
    output reg  last_ok,          // LED13
    output reg  last_corrected,   // LED14
    output reg  last_rejected     // LED15
);
    always @(posedge clk) begin
        if (reset) begin
            last_ok        <= 1'b0;
            last_corrected <= 1'b0;
            last_rejected  <= 1'b0;
        end else if (frame_error) begin
            last_ok        <= 1'b0;
            last_corrected <= 1'b0;
            last_rejected  <= 1'b1;
        end else if (word_valid) begin
            last_ok        <= no_error;
            last_corrected <= single_error_corrected;
            last_rejected  <= double_error_detected;
        end
    end
endmodule

`endif
