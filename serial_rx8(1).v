module rx_control (
    input wire clk, reset, bit_tick, start, last,
    output wire busy, read_data, check
);
    localparam [1:0] WAIT_START   = 2'b00,
                     RECEIVE_DATA = 2'b01,
                     CHECK_STOP   = 2'b10;
    reg [1:0] state, next;

    always @(posedge clk) begin
        if (reset | state == 2'b11) state <= WAIT_START;
        else if (bit_tick) state <= next;
    end

    always @(*) begin
        case (state)
        default:      next = WAIT_START;
        WAIT_START:   next = (start) ? RECEIVE_DATA : WAIT_START;
        RECEIVE_DATA: next = (last) ? CHECK_STOP : RECEIVE_DATA;
        CHECK_STOP:   next = WAIT_START;
        endcase
    end

    assign busy = (state == RECEIVE_DATA) | (state == CHECK_STOP);
    assign read_data = (state == RECEIVE_DATA);
    assign check = (state == CHECK_STOP);
endmodule

module rx_datapath (
    input wire clk, reset, bit_tick, serial_in, busy, read_data,
    output wire start, last,
    output reg [7:0] shift
);
    reg [2:0] i;
    always @(posedge clk) begin
        if (reset) begin
            shift <= 0;
            i <= 0;
        end
        else if (bit_tick & read_data) begin
            shift <= {serial_in, shift[7:1]};
            i <= i + 1;
        end
    end

    assign start = ~busy & ~serial_in;
    assign last  = (i == 7);
endmodule

module serial_rx8 (
    input wire clk, reset, bit_tick, serial_in,
    output reg [7:0] data_out,
    output reg word_valid, frame_error,
    output wire busy
);
    wire start, last, read_data, check;
    wire [7:0] shift;

    rx_control control (
        clk, reset, bit_tick, start, last,
        busy, read_data, check
    );

    rx_datapath datapath (
        clk, reset, bit_tick, serial_in, busy, read_data,
        start, last, shift
    );

    always @(posedge clk) begin
    	if (reset) begin
    	    frame_error <= 0;
    	    word_valid <= 0;
    	    data_out <= 0;
    	end
        else if (bit_tick & check) begin
            if (serial_in) begin
                word_valid <= 1;
                data_out <= shift;
            end else frame_error <= 1;
        end

        if (word_valid) word_valid <= 0;
        if (frame_error) frame_error <= 0;
    end
endmodule
