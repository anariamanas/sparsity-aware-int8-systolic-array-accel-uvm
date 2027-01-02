class accelerator_env extends uvm_env;
    `uvm_component_utils(accelerator_env)
    apb_agent ctrl;
    axis_agent wa, aa, ya;
    accelerator_scoreboard sb;
    uvm_job_coverage cov;
    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        uvm_config_db#(bit)::set(this,"wa","sink",0);
        uvm_config_db#(bit)::set(this,"aa","sink",0);
        uvm_config_db#(bit)::set(this,"ya","sink",1);
        ctrl=apb_agent::type_id::create("ctrl",this);
        wa=axis_agent::type_id::create("wa",this);
        aa=axis_agent::type_id::create("aa",this);
        ya=axis_agent::type_id::create("ya",this);
        sb=accelerator_scoreboard::type_id::create("sb",this);
        cov=uvm_job_coverage::type_id::create("cov",this);
    endfunction
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        ctrl.mon.observed.connect(sb.control_in);
        wa.mon.observed.connect(sb.weights_in);
        aa.mon.observed.connect(sb.acts_in);
        ya.mon.observed.connect(sb.results_in);
        cov.sink_mon=ya.mon;
        ctrl.mon.observed.connect(cov.control_in);
        wa.mon.observed.connect(cov.weights_in);
        aa.mon.observed.connect(cov.acts_in);
        ya.mon.observed.connect(cov.results_in);
    endfunction
endclass
