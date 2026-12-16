module edge_detector (
    input wire clk, reset, level,
    output wire rising_pulse, falling_pulse
);
    reg old_level, valid;
    always @(posedge clk) begin
        if (reset) begin
            old_level <= 0;
            valid <= 0;
        end
        else begin
            old_level <= level;
            valid <= 1;
        end
    end
    
    assign rising_pulse  = ~old_level &  level & valid;
    assign falling_pulse =  old_level & ~level & valid;
endmodule