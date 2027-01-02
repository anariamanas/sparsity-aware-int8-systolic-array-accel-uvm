class apb_monitor extends uvm_monitor;
    `uvm_component_utils(apb_monitor)
    apb_vif_t vif;
    uvm_analysis_port #(apb_item) observed;
    function new(string name, uvm_component parent);
        super.new(name,parent);
        observed=new("observed",this);
    endfunction
    task run_phase(uvm_phase phase);
        apb_item tr;
        forever begin
            @(posedge vif.clk);
            if(vif.rst_n && vif.sel && vif.enable && vif.ready) begin
                tr=apb_item::type_id::create("sample");
                tr.addr=vif.addr; tr.wr=vif.write; tr.strb=vif.strb;
                tr.prot=vif.prot; tr.wdata=vif.wdata;
                tr.rdata=vif.rdata; tr.err=vif.slverr;
                observed.write(tr);
            end
        end
    endtask
endclass
