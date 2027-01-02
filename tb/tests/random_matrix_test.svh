class random_matrix_test extends scoreboard_test;
    `uvm_component_utils(random_matrix_test)
    localparam int JOBS=36;
    int unsigned seed_value, total_rows;
    bit [5:0] seen;
    bit [31:0] fingerprint;

    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction

    // Keep a small replay signature over the generated packet contents and delays.
    function void mix(bit [7:0] b);
        fingerprint={fingerprint[26:0],fingerprint[31:27]} ^ {24'd0,b};
    endfunction

    task execute_job(int index_in_run);
        random_job opts;
        random_lane gen;
        axis_packet_seq ws, xs, ys;
        job_control_seq launch_seq, finish_seq;
        bit [8*N-1:0] packed_row;
        logic [32*N-1:0] payload;
        int unsigned job_seed;
        job_seed=seed_value+index_in_run;
        opts=new();
        gen=new();
        opts.srandom(job_seed);
        gen.srandom(job_seed ^ 32'h5a17bc39);
        if(opts.randomize()!=1)
            `uvm_fatal("RAND","Job randomization failed")
        // Six directed anchors guarantee all legal settings and extremes.
        // The remaining thirty jobs use all solver-selected fields.
        if(index_in_run<6) begin
            opts.mode=index_in_run/2;
            opts.rectify=index_in_run[0];
            case(index_in_run)
                0: begin opts.rows=1; opts.w_zero=0; opts.a_zero=0; end
                1: begin opts.rows=16; opts.w_zero=0; opts.a_zero=10; end
                2: begin opts.w_zero=10; opts.a_zero=0; end
                3: begin opts.w_zero=5; opts.a_zero=5; end
                4: begin opts.w_zero=0; opts.a_zero=10; end
                5: begin opts.w_zero=10; opts.a_zero=10; end
            endcase
        end
        ws=axis_packet_seq::type_id::create("ws");
        xs=axis_packet_seq::type_id::create("xs");
        ys=axis_packet_seq::type_id::create("ys");
        launch_seq=job_control_seq::type_id::create("launch_seq");
        finish_seq=job_control_seq::type_id::create("finish_seq");
        launch_seq.settings={opts.rectify,opts.mode};
        finish_seq.complete=1;
        mix({5'd0,launch_seq.settings});
        mix({3'd0,opts.rows});
        mix({opts.w_zero,opts.a_zero});
        for(int k=N-1;k>=0;k--) begin
            packed_row=gen.make_row(opts.w_zero);
            payload='0; payload[8*N-1:0]=packed_row;
            ws.add_beat(payload,k==0,gen.gap);
            for(int c=0;c<N;c++) mix(packed_row[8*c+:8]);
            mix({6'd0,gen.gap});
        end
        for(int r=0;r<opts.rows;r++) begin
            packed_row=gen.make_row(opts.a_zero);
            payload='0; payload[8*N-1:0]=packed_row;
            xs.add_beat(payload,r==opts.rows-1,gen.gap);
            ys.add_beat('0,0,gen.stall);
            for(int c=0;c<N;c++) mix(packed_row[8*c+:8]);
            mix({3'd0,gen.gap,gen.stall});
        end
        `uvm_info("JOB",$sformatf("N=%0d seed=%0d index=%0d mode=%0d relu=%0b rows=%0d Wzero=%0d%% Azero=%0d%%",
            N,seed_value,index_in_run,opts.mode,opts.rectify,opts.rows,
            10*opts.w_zero,10*opts.a_zero),UVM_LOW)
        launch_seq.start(env.ctrl.sqr);
        fork
            ws.start(env.wa.sqr);
            xs.start(env.aa.sqr);
            ys.start(env.ya.sqr);
        join
        if(bus.irq!==0) `uvm_fatal("IRQ","Early interrupt")
        @(negedge bus.clk);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing completion")
        finish_seq.start(env.ctrl.sqr);
        total_rows+=opts.rows;
        if(bus.irq!==0 || results.valid!==0 || env.sb.jobs!=index_in_run+1 ||
           env.sb.rows!=total_rows || env.sb.count_reads!=index_in_run+1)
            `uvm_fatal("JOB","Completion, row count or snapshot mismatch")
        seen[{opts.mode,opts.rectify}]=1;
    endtask

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        if(!$value$plusargs("JOB_SEED=%d",seed_value)) seed_value=42;
        wait(bus.rst_n===1'b1);
        for(int j=0;j<JOBS;j++) execute_job(j);
        if(seen!=6'h3f) `uvm_fatal("MODES","Missing configuration")
        `uvm_info("RANDOM",$sformatf("RANDOM PASS N=%0d seed=%0d jobs=%0d rows=%0d snapshots=%0d signature=%08h",
            N,seed_value,env.sb.jobs,env.sb.rows,env.sb.count_reads,fingerprint),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
