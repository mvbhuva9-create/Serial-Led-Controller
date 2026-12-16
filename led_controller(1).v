// Created in: Lab 6d
// Mode register + sequential LED pattern logic.
//   cmd 0 OFF       mode 0  8'h00
//   cmd 1 ON        mode 1  8'hFF
//   cmd 2 ALTERNATE mode 2  starts 8'hAA, alternates 8'hAA <-> 8'h55
//   cmd 3 CHASE     mode 3  starts 8'b00000001, rotates left LED0 -> LED7 -> LED0
//   cmd 4..F        unsupported: nothing changes
// Priority at each edge with reset = 0:
//   1. command_valid and command <= 3 : load mode and starting pattern (restart)
//   2. animation_tick                 : advance ALTERNATE / CHASE
//   3. otherwise                      : hold
// Only == is used for comparisons (convention C6): command <= 3 is
// tested as command[3:2] == 2'b00.
`ifndef LED_CONTROLLER_V
`define LED_CONTROLLER_V

module led_controller (
    input  wire       clk, reset, animation_tick,
    input  wire [3:0] command,
    input  wire       command_valid,
    output reg  [1:0] mode,
    output reg  [7:0] led_pattern
);
    localparam [1:0] OFF = 2'd0, ON = 2'd1, ALTERNATE = 2'd2, CHASE = 2'd3;

    wire supported = (command[3:2] == 2'b00);

    always @(posedge clk) begin
        if (reset) begin
            mode        <= OFF;
            led_pattern <= 8'h00;
        end else if (command_valid && supported) begin
            mode <= command[1:0];
            case (command[1:0])
                OFF:       led_pattern <= 8'h00;
                ON:        led_pattern <= 8'hFF;
                ALTERNATE: led_pattern <= 8'hAA;
                default:   led_pattern <= 8'b0000_0001;     // CHASE
            endcase
        end else if (animation_tick) begin
            case (mode)
                ALTERNATE: led_pattern <= (led_pattern == 8'hAA) ? 8'h55 : 8'hAA;
                CHASE:     led_pattern <= {led_pattern[6:0], led_pattern[7]};
                default:   led_pattern <= led_pattern;       // OFF, ON unchanged
            endcase
        end
    end
endmodule

`endif
