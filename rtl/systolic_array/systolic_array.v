// One weight tile per start. Lane 0 occupies the least significant bits.
// Transfer on valid && ready at the rising edge. Hold source data until accepted.
module systolic_array #(parameter N=4)(
    input wire clk, rst_n, start,
    input wire [1:0] mode,
    input wire w_valid,
    output wire w_ready,
    input wire [8*N-1:0] weights,
    input wire a_valid, a_last,
    output wire a_ready,
    input wire [8*N-1:0] activations,
    output wire y_valid, y_last,
    input wire y_ready,
    output wire [32*N-1:0] result, relu,
    output reg [31:0] skip_count,
    output wire busy,
    output reg done
);
    localparam IDLE=0, LOAD=1, RUN=2, DRAIN=3;
    reg [1:0] state, selected;
    integer loaded;
    assign busy = state != IDLE;
    assign w_ready = state == LOAD;
    wire load = w_valid && w_ready;
    // Empty input slots inject bubbles. A blocked output freezes the grid.
    wire advance = (state == RUN || state == DRAIN) && (!y_valid || y_ready);
    assign a_ready = state == RUN && advance;
    wire present = a_valid && state == RUN;
    wire accept = present && advance;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            done <= 0;
            loaded <= 0;
            selected <= 0;
        end else begin
            done <= 0;
            case(state)
                IDLE: if(start) begin
                    selected <= (mode == 3) ? 0 : mode;
                    loaded <= 0;
                    state <= LOAD;
                end
                LOAD: if(load) begin
                    loaded <= loaded + 1;
                    if(loaded == N-1) state <= RUN;
                end
                RUN: if(accept && a_last) state <= DRAIN;
                DRAIN: if(y_valid && y_ready && y_last) begin
                    done <= 1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end

    // Horizontal links carry {valid,last,activation}. Vertical links
    // carry weights during load and signed partial sums during compute.
    wire [9:0] east [0:N-1][0:N];
    wire [7:0] weight [0:N][0:N-1];
    wire [31:0] sum [0:N][0:N-1];
    wire [N*N-1:0] skipped;
    wire [N-1:0] aligned_valid, aligned_last;
    genvar r,c;
    generate
        for(r=0;r<N;r=r+1) begin: row
            delay_line #(10,r) skew(clk,rst_n,advance,
                {present,present && a_last,activations[8*r+:8]},east[r][0]);
            for(c=0;c<N;c=c+1) begin: col
                pe_sparse #(.LOCAL_OPERANDS(1'b1)) pe(
                    .clk(clk), .rst_n(rst_n), .en(advance),
                    .weight_load(load), .gate_mode(selected),
                    .weight_in(weight[r][c]), .weight_out(weight[r+1][c]),
                    .act_in(east[r][c][7:0]), .act_out(east[r][c+1][7:0]),
                    .valid_in(east[r][c][9]), .valid_out(east[r][c+1][9]),
                    .last_in(east[r][c][8]), .last_out(east[r][c+1][8]),
                    .acc_in(sum[r][c]), .acc_out(sum[r+1][c]),
                    .skip_pulse(skipped[r*N+c])
                );
            end
        end
        for(c=0;c<N;c=c+1) begin: output_lane
            assign weight[0][c] = weights[8*c+:8];
            assign sum[0][c] = 0;
            delay_line #(34,N-1-c) deskew(clk,rst_n,advance,
                {east[N-1][c+1][9:8],sum[N][c]},
                {aligned_valid[c],aligned_last[c],result[32*c+:32]});
            // Apply ReLU only to the completed dot product.
            assign relu[32*c+:32] = result[32*c+31] ? 32'd0 : result[32*c+:32];
        end
    endgenerate
    // Each column c crosses c+1 PEs and N-1-c deskew stages on the
    // bottom row. All lanes therefore carry the same valid bit after
    // N advances. The array SVA checks this invariant, including stalls.
    // Use one registered copy to shorten the feedback path to advance.
    assign y_valid = aligned_valid[0];
    assign y_last = &aligned_last;

    // Consume previous registered events once on the next advancing edge,
    // including the edge that transfers the final row.
    integer i;
    reg [31:0] events;
    always @(*) begin
        events = 0;
        for(i=0;i<N*N;i=i+1) events = events + {31'd0,skipped[i]};
    end
    always @(posedge clk or negedge rst_n)
        if(!rst_n) skip_count <= 0;
        else if(start && !busy) skip_count <= 0;
        else if(advance) skip_count <= skip_count + events;
endmodule
