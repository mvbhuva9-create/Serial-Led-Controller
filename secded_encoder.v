module secded_encoder(
    input wire [3:0] data_in,
    output wire [7:0] codeword
    );
    assign codeword[0] = data_in[3] ^ data_in[2] ^ data_in[0];
    assign codeword[1] = data_in[3] ^ data_in[1] ^ data_in[0];
    assign codeword[2] = data_in[3];
    assign codeword[3] = data_in[2] ^ data_in[1] ^ data_in[0];
    assign codeword[4] = data_in[2];
    assign codeword[5] = data_in[1];
    assign codeword[6] = data_in[0];
    assign codeword[7] = data_in[3] ^ data_in[2] ^ data_in[1];
endmodule
