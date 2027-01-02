class job_control_seq extends apb_register_seq;
    `uvm_object_utils(job_control_seq)
    bit [2:0] settings;
    bit complete;
    function new(string name="job_control_seq");
        super.new(name);
    endfunction
    task body();
        apb_item snapshot;
        if(!complete) begin
            check_reg(1,16,1);
            check_reg(1,4,{29'd0,settings});
            check_reg(1,0,1);
            check_reg(0,8,1);
        end else begin
            check_reg(0,8,2);
            // The scoreboard computes the value solely from monitor traffic.
            snapshot=apb_item::type_id::create("snapshot");
            start_item(snapshot);
            snapshot.addr=12; snapshot.wr=0; snapshot.strb=0;
            finish_item(snapshot);
            if(snapshot.aborted || snapshot.err!==0)
                `uvm_fatal("APB","Skip read failed")
            check_reg(1,20,1);
            check_reg(0,8,0);
        end
    endtask
endclass

class scoreboard_test extends interface_test;
    `uvm_component_utils(scoreboard_test)
    accelerator_env env;
    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        uvm_config_db#(apb_vif_t)::set(this,"env.ctrl","apb",bus);
        uvm_config_db#(input_vif_t)::set(this,"env.wa","vif",weights);
        uvm_config_db#(input_vif_t)::set(this,"env.aa","vif",acts);
        uvm_config_db#(output_vif_t)::set(this,"env.ya","vif",results);
        env=accelerator_env::type_id::create("env",this);
    endfunction

    task run_job(bit [1:0] mode,bit rectify);
        axis_packet_seq ws, xs, ys;
        job_control_seq launch_seq, finish_seq;
        logic [32*N-1:0] payload;
        int signed v;
        ws=axis_packet_seq::type_id::create("ws");
        xs=axis_packet_seq::type_id::create("xs");
        ys=axis_packet_seq::type_id::create("ys");
        launch_seq=job_control_seq::type_id::create("launch_seq");
        finish_seq=job_control_seq::type_id::create("finish_seq");
        launch_seq.settings={rectify,mode};
        finish_seq.complete=1;
        for(int k=N-1;k>=0;k--) begin
            payload='0;
            for(int c=0;c<N;c++) begin
                v=((k+2*c)%4==0) ? 0 : ((37*k+17*c+3)%256)-128;
                payload[8*c+:8]=v[7:0];
            end
            ws.add_beat(payload,k==0,k%2);
        end
        for(int r=0;r<5;r++) begin
            payload='0;
            for(int k=0;k<N;k++) begin
                v=((r+k)%3==0) ? 0 : ((r+k)%2==0 ? -128 : 127);
                payload[8*k+:8]=v[7:0];
            end
            xs.add_beat(payload,r==4,r%2);
            ys.add_beat('0,0,r==4 ? 4 : r%3);
        end
        launch_seq.start(env.ctrl.sqr);
        fork
            ws.start(env.wa.sqr);
            xs.start(env.aa.sqr);
            ys.start(env.ya.sqr);
        join
        if(bus.irq!==0) `uvm_fatal("IRQ","Premature interrupt")
        @(negedge bus.clk);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing interrupt")
        finish_seq.start(env.ctrl.sqr);
        if(bus.irq!==0 || results.valid!==0) `uvm_fatal("END","Unexpected IRQ or extra result")
    endtask

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        wait(bus.rst_n===1'b1);
        for(int m=0;m<3;m++) begin
            run_job(m[1:0],0);
            run_job(m[1:0],1);
        end
        if(env.sb.jobs!=6 || env.sb.rows!=30 || env.sb.count_reads!=6)
            `uvm_fatal("TOTALS","Expected six jobs, thirty rows and six skip snapshots")
        `uvm_info("SB",$sformatf("SCOREBOARD PASS N=%0d jobs=%0d rows=%0d snapshots=%0d",
                  N,env.sb.jobs,env.sb.rows,env.sb.count_reads),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
