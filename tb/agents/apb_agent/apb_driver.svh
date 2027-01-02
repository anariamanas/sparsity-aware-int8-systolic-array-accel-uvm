class apb_driver extends uvm_driver #(apb_item);
    `uvm_component_utils(apb_driver)
    apb_vif_t vif;
    function new(string name, uvm_component parent);
        super.new(name,parent);
    endfunction

    function void idle();
        vif.sel=0; vif.enable=0; vif.write=0; vif.addr=0;
        vif.strb=0; vif.prot=0; vif.wdata=0;
    endfunction

    // Return response fields in the original request before item_done.
    task drive_one(apb_item tr);
        tr.aborted=1;
        do @(negedge vif.clk); while(vif.rst_n!==1'b1);
        vif.sel=1; vif.enable=0; vif.addr=tr.addr; vif.prot=tr.prot;
        vif.write=tr.wr; vif.strb=tr.wr ? tr.strb : 0; vif.wdata=tr.wdata;
        @(negedge vif.clk or negedge vif.rst_n);
        if(vif.rst_n!==1'b1) return;
        vif.enable=1;
        do begin
            @(posedge vif.clk or negedge vif.rst_n);
            if(vif.rst_n!==1'b1) return;
        end while(vif.ready!==1'b1);
        tr.rdata=vif.rdata;
        tr.err=vif.slverr;
        tr.aborted=0;
        @(negedge vif.clk or negedge vif.rst_n);
    endtask

    task run_phase(uvm_phase phase);
        apb_item tr;
        idle();
        forever begin
            seq_item_port.get_next_item(tr);
            drive_one(tr);
            idle();
            seq_item_port.item_done();
        end
    endtask
endclass
