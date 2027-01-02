class apb_agent extends uvm_agent;
    `uvm_component_utils(apb_agent)
    apb_sequencer sqr;
    apb_driver drv;
    apb_monitor mon;
    apb_vif_t vif;
    function new(string name, uvm_component parent);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(apb_vif_t)::get(this,"","apb",vif))
            `uvm_fatal("VIF","APB agent needs a virtual interface")
        mon=apb_monitor::type_id::create("mon",this);
        mon.vif=vif;
        if(get_is_active()==UVM_ACTIVE) begin
            sqr=apb_sequencer::type_id::create("sqr",this);
            drv=apb_driver::type_id::create("drv",this);
            drv.vif=vif;
        end
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if(get_is_active()==UVM_ACTIVE)
            drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
endclass
