module tx_control (
    input wire clk, reset, bit_tick, start, data_end,
    output wire busy, start_bit, write_data,
    output reg done
);
    localparam [2:0] IDLE = 3'b000, WAIT = 3'b001,
                     START = 3'b010, DATA = 3'b011,
                     STOP = 3'b100;
    reg [2:0] state, next;

    always @(posedge clk) begin
        // unused states
        if (reset | (state[2] & (state[1] | state[0]))) begin
            state <= IDLE;
            done <= 0;
        end
        else if (!busy & start) state <= WAIT;
        else if (bit_tick) begin
            if (state == STOP) done <= 1;
            state <= next;
        end

        if (done) done <= 0;
    end

    always @(*) begin
        case (state)
        default: next = IDLE;
        WAIT:    next = START;
        START:   next = DATA;
        DATA:    next = (data_end) ? STOP : DATA;
        STOP:    next = IDLE;
        endcase
    end

    assign busy = state != IDLE;
    assign write_data = state == DATA;
    assign start_bit = state == START;
endmodule

module tx_datapath (
    input wire [7:0] data_in,
    input wire clk, reset, bit_tick, start,
    input wire busy, write_data, start_bit,
    output wire serial_out, data_end
);
    reg [7:0] data_latch;
    reg [2:0] i;

    always @(posedge clk) begin
        if (reset) begin
            data_latch <= 0;
            i <= 0;
        end
        else if (!busy & start) data_latch <= data_in;
        else if (bit_tick & write_data) begin
            data_latch <= data_latch >> 1;
            i <= i + 1;
        end
    end

    assign serial_out = write_data & data_latch[0] |
                        !write_data & !start_bit;
    assign data_end = i == 7;
endmodule

module serial_tx8 (
    input wire clk, reset, bit_tick, start,
    input wire [7:0] data_in,
    output wire serial_out, busy, done
);
    wire start_bit, write_data, data_end;

    tx_control control (
        clk, reset, bit_tick, start, data_end,
        busy, write_data, start_bit,
        done
    );

    tx_datapath datapath (
        data_in,
        clk, reset, bit_tick, start,
        busy, start_bit, write_data,
        serial_out, data_end
    );
endmodule