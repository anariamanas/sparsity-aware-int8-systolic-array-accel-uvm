// Count completed regular jobs separately from error and reset events.
module top_coverage #(parameter N=4)(
    input wire PCLK, PRESETn, PSEL, PENABLE, PREADY, PWRITE, PSLVERR, irq,
    input wire [7:0] PADDR,
    input wire [31:0] PWDATA, PRDATA,
    input wire [3:0] PSTRB,
    input wire s_axis_w_tvalid, s_axis_w_tready, s_axis_w_tlast,
    input wire s_axis_a_tvalid, s_axis_a_tready,
    input wire m_axis_y_tvalid, m_axis_y_tready, m_axis_y_tlast
);
    integer hits[0:31], i, rows, weights;
    bit [2:0] cfg, job_cfg;
    bit stalled, blocked, bad;
    wire bus=PSEL && PENABLE && PREADY;
    wire wr=bus && PWRITE && PSTRB[0] && !PSLVERR;
    wire rd=bus && !PWRITE && !PSLVERR;
    wire wait_last=m_axis_y_tvalid && m_axis_y_tlast && !m_axis_y_tready;
    initial for(i=0;i<32;i=i+1) hits[i]=0;
    task automatic hit(input integer idx);
        hits[idx]=hits[idx]+1;
    endtask

    always @(posedge PCLK) begin
        if(!PRESETn) begin
            if(blocked) hit(31);
            blocked=0; cfg=0;
        end else begin
            if(wr && PADDR==4) cfg=PWDATA[2:0];
            if(wr && PADDR==0 && PWDATA[0]) begin
                job_cfg=cfg; rows=0; stalled=0; weights=0; bad=0;
            end
            if(s_axis_w_tvalid && s_axis_w_tready) begin
                weights=weights+1;
                if(s_axis_w_tlast!=(weights==N)) bad=1;
            end
            if(s_axis_a_tvalid && s_axis_a_tready) rows=rows+1;
            blocked=m_axis_y_tvalid && !m_axis_y_tready;
            if(blocked) stalled=1;
            if(m_axis_y_tvalid && m_axis_y_tready && m_axis_y_tlast && !bad)
                hit({27'd0,job_cfg[1:0],job_cfg[2],rows>1,stalled});
            if(rd && PADDR==8 && wait_last && PRDATA==1) hit(24);
            if(bus && PWRITE && PADDR==0 && PSLVERR && wait_last) hit(25);
            if(bus && PWRITE && PADDR==4 && PSLVERR && s_axis_w_tready) hit(26);
            if(rd && PADDR==8 && irq && PRDATA==5) hit(27);
            if(rd && PADDR==20 && irq && PRDATA==1) hit(28);
            if(rd && PADDR==12 && PRDATA!=0) hit(29);
            if(wr && PADDR==20 && PWDATA[1] && irq && s_axis_a_tready) hit(30);
        end
    end

    task automatic report;
        integer fd, idx, covered, jobs;
        string names[24:31];
        begin
            names[24]="busy_read_final_stall"; names[25]="start_rejected_final_stall";
            names[26]="config_rejected_load"; names[27]="weight_irq_while_busy";
            names[28]="done_irq_read"; names[29]="nonzero_skip_read";
            names[30]="error_ack_before_input"; names[31]="reset_while_blocked";
            fd=$fopen($sformatf("results/simulation/top%0d.csv",N),"w");
            if(fd==0) $fatal(1,"Cannot create top coverage report");
            $fdisplay(fd,"group,bin,hits");
            covered=0; jobs=0;
            for(idx=0;idx<32;idx=idx+1) begin
                if(hits[idx]>0) covered=covered+1;
                else $display("MISS TOP index=%0d",idx);
                if(idx<24) begin
                    jobs=jobs+hits[idx];
                    $fdisplay(fd,"job,mode%0d_relu%0d_multi%0d_stall%0d,%0d",
                        idx>>3,idx[2],idx[1],idx[0],hits[idx]);
                end else $fdisplay(fd,"event,%s,%0d",names[idx],hits[idx]);
            end
            $fclose(fd);
            $display("TOP coverage N=%0d bins=%0d/32 clean_jobs=%0d",N,covered,jobs);
            if(covered!=32 || jobs!=1332) $fatal(1,"Incomplete top coverage");
        end
    endtask
endmodule
