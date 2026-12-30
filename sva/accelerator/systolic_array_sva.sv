`timescale 1ns/1ps
// Verification only. Sample transfers before the rising-edge register updates.
module systolic_array_sva #(parameter N=4)(
    input wire clk, rst_n, start, busy, done,
    input wire [1:0] state, selected, mode,
    input wire [31:0] loaded, skip_count,
    input wire w_valid, w_ready, a_valid, a_ready, a_last,
    input wire y_valid, y_ready, y_last, advance,
    input wire [N*N-1:0] skipped,
    input wire [N-1:0] aligned_valid, aligned_last,
    input wire [32*N-1:0] result, relu
);
    localparam [1:0] IDLE=0, LOAD=1, RUN=2, DRAIN=3;
    wire finish_row = y_valid && y_ready && y_last;
    wire blocked = y_valid && !y_ready;

    // Count accepted weight rows independently of the RTL counter.
    int unsigned beats;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) beats <= 0;
        else if (!busy && start) beats <= 0;
        else if (w_valid && w_ready) beats <= beats + 1;

    default clocking cb @(posedge clk); endclocking
    default disable iff (!rst_n);

    reset_state: assert property ($rose(rst_n) |->
        state == IDLE && !done && !y_valid && !y_last &&
        loaded == 0 && selected == 0 && skip_count == 0);
    controls: assert property (busy == (state != IDLE) &&
        w_ready == (state == LOAD) && a_ready == (state == RUN && !blocked) &&
        advance == ((state == RUN || state == DRAIN) && !blocked));
    idle_step: assert property (state == IDLE && !start |=> state == IDLE);
    start_tile: assert property (state == IDLE && start |=>
        state == LOAD && selected == ($past(mode) == 3 ? 0 : $past(mode)));
    mode_hold: assert property (busy |=> $stable(selected));
    weight_count: assert property (loaded == beats && beats <= N);
    load_step: assert property (state == LOAD |=>
        state == (beats == N ? RUN : LOAD));
    weights_ready: assert property ((state == RUN || state == DRAIN) |-> beats == N);
    run_step: assert property (state == RUN |=>
        state == ($past(a_valid && a_ready && a_last) ? DRAIN : RUN));
    drain_step: assert property (state == DRAIN |=>
        state == ($past(finish_row) ? IDLE : DRAIN));
    final_transfer: assert property (finish_row |=> done && !busy);
    done_origin: assert property (done |-> $past(finish_row && state == DRAIN));
    done_pulse: assert property (done |=> !done);
    stall_hold: assert property (blocked |=>
        y_valid && $stable({result,relu,y_last,skip_count,skipped,state}));
    last_valid: assert property (y_last |-> y_valid && state == DRAIN);
    lanes: assert property (aligned_valid == {N{y_valid}} &&
                            aligned_last == {N{y_last}});

    // Count registered PE pulses only on advancing edges, including final drain.
    clear_count: assert property (!busy && start |=> skip_count == 0);
    count_step: assert property (advance |=>
        skip_count == $past(skip_count) + $countones($past(skipped)));
    count_hold: assert property (!advance && (busy || !start) |=> $stable(skip_count));

    for (genvar c=0; c<N; c++) begin : check_lane
        wire signed [31:0] value = result[32*c+:32];
        rectify: assert property (y_valid |->
            relu[32*c+:32] == (value < 0 ? 32'd0 : value));
    end
endmodule

bind systolic_array systolic_array_sva #(.N(N)) array_checks (.*);
