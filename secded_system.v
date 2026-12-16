`include "secded_encoder.v"
`include "secded_decoder.v"
`include "hamming_distance8.v"

module secded_system(
    input wire [3:0] data_in,
    input wire [7:0] error_mask,
    output wire [7:0] codeword,
    output wire [7:0] received,
    output wire [7:0] corrected_codeword,
    output wire [3:0] data_out,
    output wire [2:0] syndrome,
    output wire [3:0] error_weight,
    output wire no_error,
    output wire single_error_corrected,
    output wire double_error_detected,
    output wire data_valid
);
    secded_encoder encoder (
        data_in,
        codeword
    );

    assign received = codeword ^ error_mask;
    
    secded_decoder decoder (
        received,
        data_out,
        corrected_codeword,
        syndrome,
        no_error,
        single_error_corrected,
        double_error_detected,
        data_valid
    );
    
    wire [7:0] difference;
    wire equal, within_threshold;
    
    hamming_distance8 h8 (
        codeword,
        received,
        4'b0001,
        
        difference,
        error_weight,
        equal,
        within_threshold 
    );
endmodule
