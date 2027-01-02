// Inherit APB agent construction and checking. Only agents drive the pins.
class axis_agent_test extends apb_agent_test;
    `uvm_component_utils(axis_agent_test)
    axis_agent wa, aa, ya, tap;
    typedef uvm_tlm_analysis_fifo #(axis_item) beat_fifo;
    beat_fifo wq, aq, yq, tapq;

    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        uvm_config_db#(bit)::set(this,"wa","sink",0);
        uvm_config_db#(bit)::set(this,"aa","sink",0);
        uvm_config_db#(bit)::set(this,"ya","sink",1);
        uvm_config_db#(bit)::set(this,"tap","sink",1);
        uvm_config_db#(input_vif_t)::set(this,"wa","vif",weights);
        uvm_config_db#(input_vif_t)::set(this,"aa","vif",acts);
        uvm_config_db#(output_vif_t)::set(this,"ya","vif",results);
        uvm_config_db#(output_vif_t)::set(this,"tap","vif",results);
        uvm_config_db#(uvm_bitstream_t)::set(this,"tap","is_active",UVM_PASSIVE);
        wa=axis_agent::type_id::create("wa",this);
        aa=axis_agent::type_id::create("aa",this);
        ya=axis_agent::type_id::create("ya",this);
        tap=axis_agent::type_id::create("tap",this);
        wq=new("wq",this); aq=new("aq",this);
        yq=new("yq",this); tapq=new("tapq",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if(tap.drv!=null || tap.sqr!=null || wa.drv==null || aa.drv==null || ya.drv==null)
            `uvm_fatal("ROLE","AXIS topology mismatch")
        wa.mon.observed.connect(wq.analysis_export);
        aa.mon.observed.connect(aq.analysis_export);
        ya.mon.observed.connect(yq.analysis_export);
        tap.mon.observed.connect(tapq.analysis_export);
    endfunction

    task check_stream(beat_fifo samples,axis_packet_seq expected);
        axis_item tr;
        foreach(expected.beats[i]) begin
            if(!samples.try_get(tr)) `uvm_fatal("MON","Missing transfer")
            if(tr.data!==expected.beats[i].data || tr.last!==expected.beats[i].last)
                `uvm_fatal("MON",$sformatf("%s beat %0d data=%h expected=%h",samples.get_name(),i,tr.data,expected.beats[i].data))
        end
        if(samples.used()!=0) `uvm_fatal("MON","Extra transfer")
    endtask

    task run_job(bit rectify);
        axis_packet_seq ws, asrc, ys, golden;
        axis_control_seq cfg, status_seq;
        logic [32*N-1:0] payload, answer;
        int signed val;
        int before_last;
        ws=axis_packet_seq::type_id::create("ws");
        asrc=axis_packet_seq::type_id::create("asrc");
        ys=axis_packet_seq::type_id::create("ys");
        golden=axis_packet_seq::type_id::create("golden");
        cfg=axis_control_seq::type_id::create("cfg");
        status_seq=axis_control_seq::type_id::create("status_seq");
        cfg.rectify=rectify; status_seq.completion=1;
        for(int k=N-1;k>=0;k--) begin
            payload='0; payload[8*k+:8]=1;
            ws.add_beat(payload,k==0,k%2);
        end
        // Identity weights. Exactly one zero activation per row.
        for(int r=0;r<3;r++) begin
            payload='0; answer='0;
            for(int c=0;c<N;c++) begin
                val=(c==r) ? 0 : ((c%2==1) ? -128+c+r : 127-c-r);
                payload[8*c+:8]=val[7:0];
                answer[32*c+:32]=(rectify && val<0) ? 0 : val;
            end
            asrc.add_beat(payload,r==2,r%2);
            golden.add_beat(answer,r==2,0);
            ys.add_beat('0,0,r==2 ? 5 : 1);
        end
        cfg.start(master.sqr);
        verify_log(cfg);
        before_last=ya.mon.last_stalls;
        fork
            ws.start(wa.sqr);
            asrc.start(aa.sqr);
            ys.start(ya.sqr);
        join
        if(ya.mon.last_stalls-before_last<5 || bus.irq!==0)
            `uvm_fatal("STALL","Missing final backpressure or premature IRQ")
        @(negedge bus.clk);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing completion IRQ")
        status_seq.start(master.sqr);
        verify_log(status_seq);
        if(bus.irq!==0 || results.valid!==0) `uvm_fatal("END","IRQ or result still asserted")
        check_stream(wq,ws); check_stream(aq,asrc);
        check_stream(yq,golden); check_stream(tapq,golden);
    endtask

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        wait(bus.rst_n===1'b1);
        run_job(0); run_job(1);
        if(aa.mon.stalls==0 || ya.mon.stalls!=tap.mon.stalls)
            `uvm_fatal("MON","Unexpected stall counts")
        `uvm_info("AXIS",$sformatf("AXIS AGENT PASS N=%0d jobs=2 rows=6 skips_per_job=%0d stalls=%0d",
            N,3*(N*N-N+1),ya.mon.stalls),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
