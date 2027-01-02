// AXI stream source obligations plus the array's job-level contract.
module array_axis_sva #(parameter N=4)(
    input wire clk, rst_n, start, busy, done, weight_error,
    input wire [8*N-1:0] s_axis_w_tdata, s_axis_a_tdata,
    input wire s_axis_w_tvalid, s_axis_w_tready, s_axis_w_tlast,
    input wire s_axis_a_tvalid, s_axis_a_tready, s_axis_a_tlast,
    input wire [32*N-1:0] m_axis_y_tdata,
    input wire m_axis_y_tvalid, m_axis_y_tready, m_axis_y_tlast
);
    wire launch = start && !busy;
    wire w = s_axis_w_tvalid && s_axis_w_tready;
    wire a = s_axis_a_tvalid && s_axis_a_tready;
    wire y = m_axis_y_tvalid && m_axis_y_tready;
    wire finish = y && m_axis_y_tlast;

    // Count accepted beats independently of the core FSM and output FIFO.
    integer weights, pending;
    bit active, closed, bad_weight;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || launch) begin
            active <= rst_n && launch;
            weights <= 0;
            pending <= 0;
            closed <= 0;
            bad_weight <= 0;
        end else begin
            if (w) begin
                weights <= weights + 1;
                if (s_axis_w_tlast != (weights == N-1)) bad_weight <= 1;
            end
            if (a && s_axis_a_tlast) closed <= 1;
            if (a && !y) pending <= pending + 1;
            if (y && !a) pending <= pending - 1;
            if (finish) active <= 0;
        end
    end

    // Check the two upstream sources as well as the DUT output source.
    weight_hold: assert property (@(posedge clk) disable iff (!rst_n)
        s_axis_w_tvalid && !s_axis_w_tready |=>
        s_axis_w_tvalid && $stable(s_axis_w_tdata) && $stable(s_axis_w_tlast));
    activation_hold: assert property (@(posedge clk) disable iff (!rst_n)
        s_axis_a_tvalid && !s_axis_a_tready |=>
        s_axis_a_tvalid && $stable(s_axis_a_tdata) && $stable(s_axis_a_tlast));
    result_hold: assert property (@(posedge clk) disable iff (!rst_n)
        m_axis_y_tvalid && !m_axis_y_tready |=>
        m_axis_y_tvalid && $stable(m_axis_y_tdata) && $stable(m_axis_y_tlast));

    reset_quiet: assert property (@(posedge clk)
        !rst_n |-> !m_axis_y_tvalid && !busy && !done && !weight_error);
    job_status: assert property (@(posedge clk) disable iff (!rst_n)
        busy == active && weight_error == bad_weight);
    weight_phase: assert property (@(posedge clk) disable iff (!rst_n)
        s_axis_w_tready |-> active && weights < N);
    activation_phase: assert property (@(posedge clk) disable iff (!rst_n)
        s_axis_a_tready |-> active && weights == N && !closed);
    result_order: assert property (@(posedge clk) disable iff (!rst_n)
        m_axis_y_tvalid |-> active && pending > 0 &&
        (m_axis_y_tlast == (closed && pending == 1)));
    done_after_last: assert property (@(posedge clk) disable iff (!rst_n)
        finish |=> done && !busy);
    no_spurious_done: assert property (@(posedge clk) disable iff (!rst_n)
        !finish |=> !done);
endmodule
