module synchronizer(
    input wire clk, reset, async_in,
    output wire sync_out
);
    reg f1, f2;
    always @(posedge clk) begin
        if (reset) begin
            f1 <= 0;
            f2 <= 0;
        end
        else begin
            f1 <= async_in;
            f2 <= f1;
        end
    end
    assign sync_out = f2;
endmodule