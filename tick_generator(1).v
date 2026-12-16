module tick_generator #(
    parameter integer CYCLES_PER_TICK = 10
) (
    input wire clk, reset,
    output wire tick
);
    reg [$clog2(CYCLES_PER_TICK) - 1:0] counter;
    
    always @(posedge clk) begin
        if (reset || counter == CYCLES_PER_TICK - 1) counter <= 0;
        else counter <= counter + 1; 
    end

    assign tick = (counter == CYCLES_PER_TICK - 1);
endmodule
