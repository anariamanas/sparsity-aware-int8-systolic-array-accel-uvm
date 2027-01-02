// Reuse the integrated environment, stream agents and scoreboard.
class ral_test extends scoreboard_test;
    `uvm_component_utils(ral_test)
    accelerator_regs regs;
    apb_reg_adapter adapter;
    uvm_reg_predictor #(apb_item) predictor;
    int reads, writes;

    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        regs=accelerator_regs::type_id::create("regs");
        regs.build();
        adapter=apb_reg_adapter::type_id::create("adapter");
        predictor=new("predictor",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        regs.default_map.set_sequencer(env.ctrl.sqr,adapter);
        regs.default_map.set_auto_predict(0);
        predictor.map=regs.default_map;
        predictor.adapter=adapter;
        env.ctrl.mon.observed.connect(predictor.bus_in);
    endfunction

    function void check_shadow(uvm_reg rg,uvm_reg_data_t expected);
        if(rg.get_mirrored_value()!==expected)
            `uvm_fatal("MIRROR",$sformatf("%s mirror=%h expected=%h",
                rg.get_name(),rg.get_mirrored_value(),expected))
    endfunction
    task read_check(uvm_reg rg,uvm_reg_data_t expected);
        uvm_status_e st;
        uvm_reg_data_t data;
        rg.read(st,data,UVM_FRONTDOOR,regs.default_map);
        if(st!=UVM_IS_OK || data!==expected)
            `uvm_fatal("READ",$sformatf("%s got=%h expected=%h",rg.get_name(),data,expected))
        check_shadow(rg,expected);
        reads++;
    endtask
    task write_check(uvm_reg rg,uvm_reg_data_t data,uvm_reg_data_t expected);
        uvm_status_e st;
        rg.write(st,data,UVM_FRONTDOOR,regs.default_map);
        if(st!=UVM_IS_OK) `uvm_fatal("WRITE",rg.get_name())
        check_shadow(rg,expected);
        writes++;
    endtask

    task run_phase(uvm_phase phase);
        axis_packet_seq ws, xs, ys;
        phase.raise_objection(this);
        wait(bus.rst_n===1'b1);
        @(negedge bus.clk);
        regs.reset();
        // CTRL is write only. Its reset mirror is checked without a bus read.
        check_shadow(regs.ctrl,0);
        read_check(regs.cfg,0);
        read_check(regs.status_reg,0);
        read_check(regs.skip_count,0);
        read_check(regs.irq_enable,0);
        read_check(regs.irq_status,0);
        read_check(regs.array_size,N);
        read_check(regs.version_reg,'h00010000);
        for(int i=0;i<7;i++) if(i!=3) begin
            write_check(regs.cfg,i,i);
            read_check(regs.cfg,i);
        end
        write_check(regs.irq_enable,3,3);
        read_check(regs.irq_enable,3);
        write_check(regs.ctrl,1,1);
        // A command pulse has no retained data. Retire it in the model.
        if(!regs.ctrl.predict(0)) `uvm_fatal("CTRL","Cannot retire start")
        read_check(regs.status_reg,1);

        ws=axis_packet_seq::type_id::create("ws");
        xs=axis_packet_seq::type_id::create("xs");
        ys=axis_packet_seq::type_id::create("ys");
        for(int i=0;i<N;i++) ws.add_beat('0,i==N-1,0);
        xs.add_beat('1,1,0);
        ys.add_beat('0,0,3);
        fork
            ws.start(env.wa.sqr);
            xs.start(env.aa.sqr);
            ys.start(env.ya.sqr);
        join
        @(negedge bus.clk);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing completion")
        read_check(regs.status_reg,2);
        read_check(regs.skip_count,N*N);
        read_check(regs.irq_status,1);
        // Writing the other W1C bit must leave the pending done bit set.
        write_check(regs.irq_status,2,1);
        read_check(regs.irq_status,1);
        if(bus.irq!==1) `uvm_fatal("W1C","Cleared wrong bit")
        write_check(regs.irq_status,1,0);
        read_check(regs.irq_status,0);
        read_check(regs.status_reg,0);
        if(bus.irq!==0 || env.sb.jobs!=1 || env.sb.count_reads!=1)
            `uvm_fatal("RAL","Completion checks failed")
        `uvm_info("RAL",$sformatf("RAL PASS N=%0d reads=%0d writes=%0d skips=%0d",
            N,reads,writes,N*N),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
