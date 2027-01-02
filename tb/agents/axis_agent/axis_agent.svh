class axis_agent extends uvm_agent;
    `uvm_component_utils(axis_agent)
    axis_monitor mon;
    axis_driver drv;
    axis_sequencer sqr;
    bit sink;
    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(bit)::get(this,"","sink",sink))
            `uvm_fatal("ROLE","Missing AXIS role")
        mon=axis_monitor::type_id::create("mon",this);
        mon.sink=sink;
        if(sink) begin
            if(!uvm_config_db#(output_vif_t)::get(this,"","vif",mon.dst))
                `uvm_fatal("VIF","Missing sink interface")
        end else begin
            if(!uvm_config_db#(input_vif_t)::get(this,"","vif",mon.src))
                `uvm_fatal("VIF","Missing source interface")
        end
        if(get_is_active()==UVM_ACTIVE) begin
            sqr=axis_sequencer::type_id::create("sqr",this);
            drv=axis_driver::type_id::create("drv",this);
            drv.sink=sink;
            if(sink) drv.dst=mon.dst;
            else drv.src=mon.src;
        end
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if(get_is_active()==UVM_ACTIVE)
            drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
endclass
