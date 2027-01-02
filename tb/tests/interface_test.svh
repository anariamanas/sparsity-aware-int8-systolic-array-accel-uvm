// Directed connectivity test before the reusable agents take over driving.
class interface_test extends uvm_test;
    `uvm_component_utils(interface_test)
    apb_vif_t bus;
    input_vif_t weights, acts;
    output_vif_t results;

    function new(string name="interface_test", uvm_component parent=null);
        super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(apb_vif_t)::get(this,"","apb",bus))
            `uvm_fatal("VIF","Missing APB")
        if(!uvm_config_db#(input_vif_t)::get(this,"","weights",weights))
            `uvm_fatal("VIF","Missing weights")
        if(!uvm_config_db#(input_vif_t)::get(this,"","acts",acts))
            `uvm_fatal("VIF","Missing activations")
        if(!uvm_config_db#(output_vif_t)::get(this,"","results",results))
            `uvm_fatal("VIF","Missing results")
    endfunction

    // Drive on falling edges and sample handshakes at rising edges.
    task automatic access_reg(bit wr, bit [7:0] addr, bit [31:0] value);
        bus.addr=addr; bus.sel=1; bus.enable=0; bus.write=wr;
        bus.wdata=wr ? value : 0; bus.strb=wr ? 4'hf : 0;
        @(negedge bus.clk);
        bus.enable=1;
        @(posedge bus.clk);
        if(bus.ready!==1 || bus.slverr!==0 || (!wr && bus.rdata!==value))
            `uvm_fatal("APB",$sformatf("offset=%h data=%h expected=%h",addr,bus.rdata,value))
        @(negedge bus.clk);
        bus.enable=0; bus.sel=0;
    endtask

    task run_phase(uvm_phase phase);
        logic [32*N-1:0] expected;
        int i;
        phase.raise_objection(this);
        bus.sel=0; bus.enable=0; bus.addr=0; bus.write=0;
        bus.wdata=0; bus.strb=0; bus.prot=0;
        weights.valid=0; weights.last=0; weights.data='0;
        acts.valid=0; acts.last=0; acts.data='0; results.ready=0;
        wait(bus.rst_n===1'b1);
        @(negedge bus.clk);
        access_reg(0,24,N);
        access_reg(1,16,1);
        access_reg(1,4,2);
        access_reg(1,0,1);
        access_reg(0,8,1);

        // Identity matrix, bottom row first.
        for(i=N-1;i>=0;i=i-1) begin
            weights.data='0;
            weights.data[8*i+:8]=8'd1;
            weights.last=(i==0); weights.valid=1;
            do @(posedge bus.clk); while(weights.ready!==1'b1);
            @(negedge bus.clk);
        end
        weights.valid=0; weights.last=0;
        expected='0;
        for(i=1;i<N;i=i+1) begin
            acts.data[8*i+:8]=i[0] ? 8'h80 : 8'h7f;
            expected[32*i+:32]=i[0] ? 32'hffffff80 : 32'd127;
        end
        acts.valid=1; acts.last=1;
        do @(posedge bus.clk); while(acts.ready!==1'b1);
        @(negedge bus.clk);
        acts.valid=0; acts.last=0;
        do @(posedge bus.clk); while(results.valid!==1'b1);
        repeat(3) begin
            if(results.valid!==1 || results.last!==1 ||
               results.data!==expected || bus.irq!==0)
                `uvm_fatal("AXIS","Incorrect or unstable stalled result")
            @(posedge bus.clk);
        end
        @(negedge bus.clk);
        results.ready=1;
        @(posedge bus.clk);
        if(results.valid!==1 || results.last!==1 || results.data!==expected)
            `uvm_fatal("AXIS","Final transfer mismatch")
        @(negedge bus.clk);
        results.ready=0;
        access_reg(0,8,2);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing completion interrupt")
        // N-1 nonzero diagonal products remain for a row with lane zero cleared.
        access_reg(0,12,N*N-N+1);
        access_reg(1,20,1);
        if(bus.irq!==0 || results.valid!==0)
            `uvm_fatal("IRQ","Interrupt or result still active")
        `uvm_info("LINK",$sformatf("INTERFACE PASS N=%0d skips=%0d",N,N*N-N+1),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
