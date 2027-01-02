class axis_monitor extends uvm_monitor;
    `uvm_component_utils(axis_monitor)
    input_vif_t src;
    output_vif_t dst;
    bit sink;
    int stalls, last_stalls;
    uvm_analysis_port #(axis_item) observed;
    function new(string name,uvm_component parent);
        super.new(name,parent);
        observed=new("observed",this);
    endfunction
    task run_phase(uvm_phase phase);
        axis_item tr;
        logic valid, ready, last, reset_n;
        logic [32*N-1:0] data, saved;
        bit blocked;
        logic saved_last;
        forever begin
            if(sink) begin
                @(posedge dst.clk);
                reset_n=dst.rst_n; data=dst.data; last=dst.last;
                valid=dst.valid; ready=dst.ready;
            end else begin
                @(posedge src.clk);
                reset_n=src.rst_n; data='0; data[8*N-1:0]=src.data;
                last=src.last; valid=src.valid; ready=src.ready;
            end
            if(!reset_n) blocked=0;
            else begin
                if(blocked && (valid!==1 || data!==saved || last!==saved_last))
                    `uvm_fatal("STALL","Payload changed before acceptance")
                blocked=valid && !ready;
                if(blocked) begin
                    saved=data; saved_last=last;
                    stalls++;
                    if(last) last_stalls++;
                end
                if(valid && ready) begin
                    tr=axis_item::type_id::create("sample");
                    tr.data=data; tr.last=last;
                    observed.write(tr);
                end
            end
        end
    endtask
endclass
