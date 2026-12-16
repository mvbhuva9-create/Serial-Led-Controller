`include "synchronizer.v"
`include "debouncer.v"
`include "edge_detector.v"

module button_conditioner #(
    parameter integer STABLE_CYCLES = 1_000_000
) (
    input wire clk, reset, button_in,
    output wire debounced_level,
    output wire press_pulse, release_pulse
);
    wire sync;

    synchronizer s (
        clk,
        reset,
        button_in,
        
        sync
    );
    
    debouncer #(STABLE_CYCLES) d (
        clk,
        reset,
        sync,
        
        debounced_level
    );
    
    edge_detector e (
        clk,
        reset,
        debounced_level,
        
        press_pulse,
        release_pulse
    );
endmodule