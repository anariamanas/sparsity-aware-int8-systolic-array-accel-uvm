// Reconstruct control, skip counts and IRQ timing from external transfers.
module accelerator_top_sva #(parameter N=4)(
    input wire PCLK, PRESETn, PSEL, PENABLE, PREADY, PWRITE, PSLVERR, irq,
    input wire [7:0] PADDR,
    input wire [31:0] PWDATA, PRDATA,
    input wire [3:0] PSTRB,
    input wire [8*N-1:0] s_axis_w_tdata, s_axis_a_tdata,
    input wire s_axis_w_tvalid, s_axis_w_tready, s_axis_w_tlast,
    input wire s_axis_a_tvalid, s_axis_a_tready,
    input wire m_axis_y_tvalid, m_axis_y_tready, m_axis_y_tlast,
    input wire [32*N-1:0] m_axis_y_tdata
);
    wire transfer=PSEL && PENABLE && PREADY && !PSLVERR;
    wire wr=transfer && PWRITE && PSTRB[0];
    wire rd=transfer && !PWRITE;
    wire launch=wr && PADDR==0 && PWDATA[0];
    wire load=s_axis_w_tvalid && s_axis_w_tready;
    wire consume=s_axis_a_tvalid && s_axis_a_tready;
    wire finish=m_axis_y_tvalid && m_axis_y_tready && m_axis_y_tlast;
    bit active, malformed, finished_q, fault_q;
    bit [2:0] cfg, selected;
    bit [1:0] enables, pending;
    integer loaded, zero_weights[0:N-1];
    integer row_zeros, row_skips, k;
    bit [31:0] skips, snapshot;

    // Beat zero loads the bottom row. For each zero activation in V2,
    // count the entire row exactly once, including any zero weights.
    always_comb begin
        row_zeros=0;
        row_skips=0;
        for(k=0;k<N;k=k+1) begin
            if(s_axis_w_tdata[8*k+:8]==0) row_zeros=row_zeros+1;
            if(selected[1:0]==2 && s_axis_a_tdata[8*k+:8]==0)
                row_skips=row_skips+N;
            else if(selected[1:0]!=0) row_skips=row_skips+zero_weights[k];
        end
    end
    always @(posedge PCLK or negedge PRESETn) begin
        if(!PRESETn) begin
            active<=0; malformed<=0; loaded<=0; cfg<=0; selected<=0;
            finished_q<=0; fault_q<=0; enables<=0; pending<=0;
            skips<=0; snapshot<=0;
        end else begin
            if(wr && PADDR==4) cfg<=PWDATA[2:0];
            if(wr && PADDR==16) enables<=PWDATA[1:0];
            if(launch) begin
                active<=1; selected<=cfg; loaded<=0; malformed<=0; skips<=0;
            end
            fault_q<=0;
            if(load && loaded<N) begin
                zero_weights[N-1-loaded]<=row_zeros;
                loaded<=loaded+1;
                if(!malformed && s_axis_w_tlast!=(loaded==N-1)) begin
                    malformed<=1; fault_q<=1;
                end
            end
            if(consume) skips<=skips+row_skips;
            if(finish) active<=0;
            // The wrapper registers events before APB samples them.
            finished_q<=finish;
            if(wr && PADDR==20) pending<=pending & ~PWDATA[1:0];
            if(finished_q) begin
                snapshot<=skips;
                pending[0]<=1;
            end
            if(fault_q) pending[1]<=1;
        end
    end

    launch_load: assert property (@(posedge PCLK) disable iff(!PRESETn)
        launch |=> s_axis_w_tready && !s_axis_a_tready);
    weights_complete: assert property (@(posedge PCLK) disable iff(!PRESETn)
        load && loaded==N-1 |=> s_axis_a_tready && !s_axis_w_tready);
    job_required: assert property (@(posedge PCLK) disable iff(!PRESETn)
        load || consume || m_axis_y_tvalid |-> active);
    live_status: assert property (@(posedge PCLK) disable iff(!PRESETn)
        rd && PADDR==8 |-> PRDATA[2:0]=={pending,active});
    irq_timing: assert property (@(posedge PCLK) disable iff(!PRESETn)
        irq==(|(enables & pending)));
    irq_readback: assert property (@(posedge PCLK) disable iff(!PRESETn)
        rd && PADDR==20 |-> PRDATA[1:0]==pending);
    skip_snapshot: assert property (@(posedge PCLK) disable iff(!PRESETn)
        rd && PADDR==12 |-> PRDATA==snapshot);
    genvar c;
    generate for(c=0;c<N;c=c+1) begin: lanes
        relu_sign: assert property (@(posedge PCLK) disable iff(!PRESETn)
            m_axis_y_tvalid && selected[2] |-> !m_axis_y_tdata[32*c+31]);
    end endgenerate
endmodule
