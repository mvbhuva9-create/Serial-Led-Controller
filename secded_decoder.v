`include "maskgen.v"

module secded_decoder (
    input wire [7:0] received,
    output wire [3:0] data_out,
    output wire [7:0] corrected_codeword,
    output wire [2:0] syndrome,
    output wire no_error,
    output wire single_error_corrected,
    output wire double_error_detected,
    output wire data_valid
 );
    wire parity;
    wire [6:0] mask;
    assign parity = ^ received;

    assign syndrome[0] = received[0] ^ received[2] ^ received[4] ^ received[6];
    assign syndrome[1] = received[1] ^ received[2] ^ received[5] ^ received[6];
    assign syndrome[2] = received[3] ^ received[4] ^ received[5] ^ received[6];
    
    assign no_error = ~(| syndrome) & ~parity;
    assign single_error_corrected = parity;
    assign double_error_detected = (| syndrome) & ~parity;
    assign corrected_codeword[7] = (~(| syndrome) & parity) ^ received[7];
    
    maskgen mg(syndrome, mask);
    assign corrected_codeword[6:0] = received[6:0] ^ mask;
    
    assign data_valid = no_error | single_error_corrected; 
    assign data_out[3] = corrected_codeword[2];
    assign data_out[2] = corrected_codeword[4];
    assign data_out[1] = corrected_codeword[5];
    assign data_out[0] = corrected_codeword[6];
endmodule
