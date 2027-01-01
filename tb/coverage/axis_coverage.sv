// Passive monitor. Sample settled pin values on each transfer edge.
// Event counts survive reset. Only completed well-framed jobs enter the cross.
module axis_coverage #(parameter N=4)(
    input wire clk, rst_n, busy, start, relu_en, done, weight_error,
    input wire [1:0] mode,
    input wire s_axis_w_tvalid, s_axis_w_tready, s_axis_w_tlast,
    input wire s_axis_a_tvalid, s_axis_a_tready, s_axis_a_tlast,
    input wire m_axis_y_tvalid, m_axis_y_tready, m_axis_y_tlast
);
    integer hits[0:47];
    integer weights, rows, i;
    bit [2:0] config_bits;
    bit stalled, blocked, early, missing;
    initial for(i=0;i<48;i=i+1) hits[i]=0;

    task automatic hit(input integer idx);
        hits[idx]=hits[idx]+1;
    endtask

    always @(posedge clk) begin
        if(!rst_n) begin
            if(blocked) hit(46);
            blocked=0;
        end else begin
            if(start && !busy) begin
                config_bits={mode,relu_en};
                weights=0; rows=0; stalled=0; early=0; missing=0;
            end
            if(s_axis_w_tvalid && !s_axis_w_tready) hit(32);
            if(s_axis_w_tready && !s_axis_w_tvalid) hit(33);
            if(s_axis_w_tvalid && s_axis_w_tready) begin
                weights=weights+1;
                if(s_axis_w_tlast && weights<N) early=1;
                if(!s_axis_w_tlast && weights==N) missing=1;
                if(s_axis_w_tlast && weights==N) hit(34);
            end
            if(s_axis_a_tvalid && !s_axis_a_tready) hit(35);
            if(s_axis_a_tready && !s_axis_a_tvalid) hit(36);
            if(s_axis_a_tvalid && s_axis_a_tready) begin
                rows=rows+1;
                hit(s_axis_a_tlast ? 38 : 37);
            end
            if(blocked && m_axis_y_tvalid && m_axis_y_tready) hit(43);
            blocked=m_axis_y_tvalid && !m_axis_y_tready;
            if(blocked) begin
                stalled=1;
                hit(m_axis_y_tlast ? 40 : 39);
                if(start && busy) hit(47);
            end
            if(m_axis_y_tvalid && m_axis_y_tready)
                hit(m_axis_y_tlast ? 42 : 41);
            if(done) begin
                if(early && weight_error) hit(44);
                if(missing && weight_error) hit(45);
                if(!early && !missing && !weight_error)
                    hit({27'd0,config_bits,rows>1,stalled});
            end
        end
    end

    task automatic report;
        integer fd, idx, covered, clean;
        string names[32:47];
        begin
            names[32]="weight_wait"; names[33]="weight_gap";
            names[34]="weight_last_on_time"; names[35]="activation_wait";
            names[36]="activation_gap"; names[37]="activation_transfer";
            names[38]="activation_last_transfer"; names[39]="output_stall";
            names[40]="output_last_stall"; names[41]="output_transfer";
            names[42]="output_last_transfer"; names[43]="output_resume";
            names[44]="early_weight_last_detected";
            names[45]="missing_weight_last_detected";
            names[46]="reset_during_output_stall";
            names[47]="start_while_busy_and_stalled";
            fd=$fopen($sformatf("results/simulation/axis%0d.csv",N),"w");
            if(fd==0) $fatal(1,"Cannot write AXIS coverage");
            $fdisplay(fd,"group,bin,hits");
            covered=0; clean=0;
            for(idx=0;idx<48;idx=idx+1) begin
                if(hits[idx]>0) covered=covered+1;
                if(idx<32) begin
                    clean=clean+hits[idx];
                    $fdisplay(fd,"job,mode%0d_relu%0d_multi%0d_stall%0d,%0d",
                        idx>>3,idx[2],idx[1],idx[0],hits[idx]);
                end else $fdisplay(fd,"event,%s,%0d",names[idx],hits[idx]);
            end
            $fclose(fd);
            $display("AXIS coverage N=%0d bins=%0d/48 clean_jobs=%0d",N,covered,clean);
            if(covered!=48 || clean!=1776) $fatal(1,"Incomplete AXIS coverage");
        end
    endtask
endmodule
