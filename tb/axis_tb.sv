`timescale 1ns/1ps
module axis_tb #(parameter N=4);
    bit clk, rst_n, start, relu_en;
    logic [1:0] mode;
    wire busy, done, weight_error;
    wire [31:0] skip_count;
    logic [8*N-1:0] s_axis_w_tdata, s_axis_a_tdata;
    bit s_axis_w_tvalid, s_axis_w_tlast, s_axis_a_tvalid, s_axis_a_tlast;
    wire s_axis_w_tready, s_axis_a_tready;
    wire [32*N-1:0] m_axis_y_tdata;
    wire m_axis_y_tvalid, m_axis_y_tlast;
    bit m_axis_y_tready;
    array_axis #(.N(N)) dut(.*);
    array_axis_sva #(.N(N)) checks(.*);
    axis_coverage #(.N(N)) cov(.*);
    always #5 clk = !clk;
    integer fd, rc, rows, skips[0:3], i, j, jobs, stalls;
    logic [8*N-1:0] w[0:N-1], a[0:31];
    logic [32*N-1:0] raw[0:31], rect[0:31];

    task automatic run_job(input integer sel, input bit rectify,
                           input integer fault, input bit abort_job, input bit stress);
        integer k, sent, got, tick;
        bit held, blocked, last_waited;
        begin
            start=1; mode=sel[1:0]; relu_en=rectify;
            // Offer beat zero before ready and keep it stable through acceptance.
            s_axis_w_tvalid=1; s_axis_w_tdata=w[0]; s_axis_w_tlast=(fault==1);
            @(negedge clk);
            start=0; mode=0; relu_en=!rectify;
            if(!busy || done || weight_error) $fatal(1,"launch");
            for(k=0;k<N;k=k+1) begin
                if(stress && k!=0 && k%2==0) @(negedge clk);
                if(!s_axis_w_tready || s_axis_a_tready) $fatal(1,"load");
                s_axis_w_tvalid=1; s_axis_w_tdata=w[k];
                s_axis_w_tlast=(k==N-1 && fault!=2) || (fault==1 && k==0);
                @(negedge clk);
                s_axis_w_tvalid=0;
            end
            if(weight_error !== (fault!=0) || s_axis_w_tready) $fatal(1,"framing");
            sent=0; got=0; tick=0; held=0; blocked=0; last_waited=0;
            while(got<rows) begin
                if(!held) begin
                    s_axis_a_tvalid=sent<rows && (!stress || tick%7!=3);
                    s_axis_a_tlast=s_axis_a_tvalid && sent==rows-1;
                    if(sent<rows) s_axis_a_tdata=a[sent];
                end
                m_axis_y_tready=!stress || (tick%9>=5);
                if(stress && m_axis_y_tvalid && m_axis_y_tlast && !last_waited) begin
                    m_axis_y_tready=0; last_waited=1;
                    start=1; // Busy starts must be ignored even after core drain.
                end else start=0;
                #2;
                if(!busy || done || tick>500 || weight_error!==(fault!=0))
                    $fatal(1,"status job=%0d tick=%0d",jobs,tick);
                held=s_axis_a_tvalid && !s_axis_a_tready;
                if(s_axis_a_tvalid && s_axis_a_tready) sent=sent+1;
                if(blocked && !m_axis_y_tvalid) $fatal(1,"lost valid");
                blocked=m_axis_y_tvalid && !m_axis_y_tready;
                if(blocked) stalls=stalls+1;
                if(m_axis_y_tvalid) begin
                    if(got>=sent || m_axis_y_tlast!==(got==rows-1) ||
                       m_axis_y_tdata!==(rectify ? rect[got] : raw[got]))
                        $fatal(1,"result job=%0d row=%0d",jobs,got);
                    if(m_axis_y_tready) got=got+1;
                end
                tick=tick+1;
                @(negedge clk);
                if(abort_job && blocked) begin
                    rst_n=0; start=0; s_axis_a_tvalid=0;
                    @(negedge clk);
                    if(busy || done || m_axis_y_tvalid || weight_error || skip_count!=0)
                        $fatal(1,"reset");
                    rst_n=1;
                    return;
                end
            end
            if(abort_job || !done || busy || m_axis_y_tvalid || skip_count!==skips[sel])
                $fatal(1,"completion job=%0d",jobs);
            @(negedge clk);
            if(done || busy || m_axis_y_tvalid) $fatal(1,"idle");
            jobs=jobs+1;
        end
    endtask

    initial begin
        jobs=0; stalls=0; skips[3]=0;
        repeat(3) @(negedge clk);
        rst_n=1;
        fd=$fopen($sformatf("build/vectors%0d.txt",N),"r");
        if(fd==0) $fatal(1,"missing vectors");
        rc=$fscanf(fd,"%d %d %d %d",rows,skips[0],skips[1],skips[2]);
        while(rc==4) begin
            if(rows<1 || rows>32) $fatal(1,"rows");
            for(i=0;i<N;i=i+1)
                if($fscanf(fd,"%h",w[i])!=1) $fatal(1,"weight");
            for(i=0;i<rows;i=i+1)
                if($fscanf(fd,"%h %h %h",a[i],raw[i],rect[i])!=3) $fatal(1,"row");
            if(jobs==0) begin
                run_job(2,1,1,1,1);
                run_job(1,0,1,0,1);
                run_job(2,1,2,0,1);
            end
            for(j=0;j<4;j=j+1) begin
                run_job(j,0,0,0,1);
                run_job(j,1,0,0,1);
                run_job(j,0,0,0,0);
                run_job(j,1,0,0,0);
            end
            rc=$fscanf(fd,"%d %d %d %d",rows,skips[0],skips[1],skips[2]);
        end
        if(jobs!=1778 || stalls==0) $fatal(1,"coverage");
        cov.report();
        $display("PASS AXIS N=%0d jobs=%0d stalls=%0d reset=1",N,jobs,stalls);
        $finish;
    end
endmodule
