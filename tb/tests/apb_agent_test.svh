// Reuse virtual interface lookup only. The driver owns the APB pins.
class apb_agent_test extends interface_test;
    `uvm_component_utils(apb_agent_test)
    apb_agent master, observer;
    uvm_tlm_analysis_fifo #(apb_item) active_q, passive_q;

    function new(string name="apb_agent_test", uvm_component parent=null);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        uvm_config_db#(apb_vif_t)::set(this,"master","apb",bus);
        uvm_config_db#(apb_vif_t)::set(this,"observer","apb",bus);
        uvm_config_db#(uvm_bitstream_t)::set(this,"observer","is_active",UVM_PASSIVE);
        master=apb_agent::type_id::create("master",this);
        observer=apb_agent::type_id::create("observer",this);
        active_q=new("active_q",this);
        passive_q=new("passive_q",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if(observer.drv!=null || observer.sqr!=null || master.drv==null)
            `uvm_fatal("AGENT","Invalid active/passive topology")
        master.mon.observed.connect(active_q.analysis_export);
        observer.mon.observed.connect(passive_q.analysis_export);
    endfunction

    function void compare_sample(apb_item a, apb_item b);
        if({a.addr,a.wr,a.strb,a.prot,a.wdata,a.rdata,a.err} !==
           {b.addr,b.wr,b.strb,b.prot,b.wdata,b.rdata,b.err})
            `uvm_fatal("MON",$sformatf("Monitor mismatch at offset %h",a.addr))
    endfunction
    task verify_log(apb_register_seq seq);
        apb_item a,b;
        foreach(seq.history[i]) begin
            if(!active_q.try_get(a)) `uvm_fatal("MON","Missing active sample")
            if(!passive_q.try_get(b)) `uvm_fatal("MON","Missing passive sample")
            compare_sample(seq.history[i],a);
            compare_sample(seq.history[i],b);
        end
        if(active_q.used()!=0 || passive_q.used()!=0)
            `uvm_fatal("MON","Unexpected transfer")
    endtask

    task run_phase(uvm_phase phase);
        apb_register_seq regs;
        apb_completion_seq finish_regs;
        phase.raise_objection(this);
        weights.valid=0; weights.last=0; weights.data='0;
        acts.valid=0; acts.last=0; acts.data='0; results.ready=0;
        regs=apb_register_seq::type_id::create("regs");
        finish_regs=apb_completion_seq::type_id::create("finish_regs");
        wait(bus.rst_n===1'b1);
        regs.start(master.sqr);
        verify_log(regs);
        // Complete the real job with zero weights and nonzero activations.
        @(negedge bus.clk);
        for(int i=0;i<N;i++) begin
            weights.valid=1; weights.last=(i==N-1);
            do @(posedge bus.clk); while(weights.ready!==1'b1);
            @(negedge bus.clk);
        end
        weights.valid=0; weights.last=0;
        acts.data={N{8'h01}}; acts.valid=1; acts.last=1;
        do @(posedge bus.clk); while(acts.ready!==1'b1);
        @(negedge bus.clk);
        acts.valid=0; acts.last=0; results.ready=1;
        do @(posedge bus.clk); while(results.valid!==1'b1);
        if(results.data!=='0 || results.last!==1'b1 || bus.irq!==0)
            `uvm_fatal("RESULT","Wrong output or premature IRQ")
        @(negedge bus.clk);
        results.ready=0;
        @(negedge bus.clk);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing done IRQ")
        finish_regs.start(master.sqr);
        verify_log(finish_regs);
        if(bus.irq!==0) `uvm_fatal("IRQ","IRQ clear failed")
        `uvm_info("APB",$sformatf("APB AGENT PASS N=%0d transfers=%0d expected_errors=%0d skips=%0d",
            N,regs.count+finish_regs.count,regs.rejected,N*N),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
