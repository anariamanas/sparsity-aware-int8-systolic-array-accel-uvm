// Sources insert gaps before valid. The sink can stall an offered beat.
class axis_driver extends uvm_driver #(axis_item);
    `uvm_component_utils(axis_driver)
    input_vif_t src;
    output_vif_t dst;
    bit sink;
    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction

    function void idle();
        if(sink) dst.ready=0;
        else begin
            src.valid=0; src.last=0; src.data='0;
        end
    endfunction

    task send_beat(axis_item tr);
        do @(negedge src.clk); while(src.rst_n!==1'b1);
        repeat(tr.delay_cycles) begin
            @(negedge src.clk or negedge src.rst_n);
            if(!src.rst_n) return;
        end
        src.data=tr.data[8*N-1:0]; src.last=tr.last; src.valid=1;
        do begin
            @(posedge src.clk or negedge src.rst_n);
            if(!src.rst_n) return;
        end while(src.ready!==1'b1);
        tr.aborted=0;
        @(negedge src.clk or negedge src.rst_n);
    endtask

    task receive_beat(axis_item tr);
        do @(negedge dst.clk); while(dst.rst_n!==1'b1);
        if(tr.delay_cycles!=0) begin
            while(dst.valid!==1'b1) begin
                @(negedge dst.clk or negedge dst.rst_n);
                if(!dst.rst_n) return;
            end
            repeat(tr.delay_cycles) begin
                @(negedge dst.clk or negedge dst.rst_n);
                if(!dst.rst_n) return;
            end
        end
        dst.ready=1;
        do begin
            @(posedge dst.clk or negedge dst.rst_n);
            if(!dst.rst_n) return;
        end while(dst.valid!==1'b1);
        tr.data=dst.data; tr.last=dst.last; tr.aborted=0;
        @(negedge dst.clk or negedge dst.rst_n);
    endtask

    task run_phase(uvm_phase phase);
        axis_item tr;
        idle();
        forever begin
            seq_item_port.get_next_item(tr);
            tr.aborted=1;
            if(sink) receive_beat(tr);
            else send_beat(tr);
            idle();
            seq_item_port.item_done();
        end
    endtask
endclass
