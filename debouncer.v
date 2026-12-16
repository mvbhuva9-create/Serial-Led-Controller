module debouncer #(
    parameter integer STABLE_CYCLES = 1_000_000
) (
    input wire clk, reset, sync_in,
    output reg debounced_level
);
    reg [$clog2(STABLE_CYCLES) - 1:0] counter;
    
    always @(posedge clk) begin
        if (reset) begin
            counter <= 0;
            debounced_level <= 0;
        end else if (debounced_level == sync_in) counter <= 0;
        else begin
            counter <= counter + 1;
            if (counter == STABLE_CYCLES - 1) begin
                debounced_level <= sync_in;
                counter <= 0;
            end
        end
    end
endmodule