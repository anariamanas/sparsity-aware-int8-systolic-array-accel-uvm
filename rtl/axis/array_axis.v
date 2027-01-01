// One complete weight packet and one activation packet per accepted start.
module array_axis #(parameter N=4)(
    input wire clk, rst_n, start, relu_en,
    input wire [1:0] mode,
    output wire busy,
    output reg done, weight_error,
    output wire [31:0] skip_count,
    input wire [8*N-1:0] s_axis_w_tdata, s_axis_a_tdata,
    input wire s_axis_w_tvalid, s_axis_w_tlast,
    output wire s_axis_w_tready,
    input wire s_axis_a_tvalid, s_axis_a_tlast,
    output wire s_axis_a_tready,
    output wire [32*N-1:0] m_axis_y_tdata,
    output wire m_axis_y_tvalid, m_axis_y_tlast,
    input wire m_axis_y_tready
);
    wire core_busy, core_valid, core_last;
    wire [32*N-1:0] raw, rectified;
    reg use_relu;
    reg [3:0] loaded;
    reg [1:0] count;
    reg [32*N:0] front, back;
    assign busy = core_busy || (count != 0);
    wire launch = start && !busy;
    wire room = count != 2;
    wire push = core_valid && room;
    wire pop = m_axis_y_tvalid && m_axis_y_tready;
    wire [32*N:0] incoming = {core_last, use_relu ? rectified : raw};
    assign m_axis_y_tvalid = count != 0;
    assign {m_axis_y_tlast,m_axis_y_tdata} = front;

    systolic_array #(.N(N)) core(
        .clk(clk), .rst_n(rst_n), .start(launch), .mode(mode),
        .w_valid(s_axis_w_tvalid), .w_ready(s_axis_w_tready),
        .weights(s_axis_w_tdata), .activations(s_axis_a_tdata),
        .a_valid(s_axis_a_tvalid), .a_ready(s_axis_a_tready),
        .a_last(s_axis_a_tlast), .y_valid(core_valid), .y_ready(room),
        .y_last(core_last), .result(raw), .relu(rectified),
        .skip_count(skip_count), .busy(core_busy), .done()
    );

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            use_relu <= 0;
            loaded <= 0;
            weight_error <= 0;
        end else if (launch) begin
            use_relu <= relu_en;
            loaded <= 0;
            weight_error <= 0;
        end else if (s_axis_w_tvalid && s_axis_w_tready) begin
            if (s_axis_w_tlast != ({28'd0,loaded} == N-1)) weight_error <= 1;
            loaded <= loaded + 1'b1;
        end

    // Only occupancy and done need reset. Data is ignored while empty.
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            count <= 0;
            done <= 0;
        end else begin
            done <= pop && m_axis_y_tlast;
            if (push && !pop) count <= count + 1'b1;
            else if (pop && !push) count <= count - 1'b1;
        end

    always @(posedge clk) begin
        if (push) begin
            if (count == 0 || pop) front <= incoming;
            else back <= incoming;
        end else if (pop && count == 2) front <= back;
    end
endmodule
