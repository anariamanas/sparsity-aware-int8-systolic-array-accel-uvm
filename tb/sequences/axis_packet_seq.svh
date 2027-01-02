class axis_packet_seq extends uvm_sequence #(axis_item);
    `uvm_object_utils(axis_packet_seq)
    axis_item beats[$];
    function new(string name="axis_packet_seq");
        super.new(name);
    endfunction
    function void add_beat(logic [32*N-1:0] payload,bit is_last,int unsigned cycles);
        axis_item tr;
        tr=axis_item::type_id::create("beat");
        tr.data=payload; tr.last=is_last; tr.delay_cycles=cycles;
        beats.push_back(tr);
    endfunction
    task body();
        foreach(beats[i]) begin
            start_item(beats[i]);
            finish_item(beats[i]);
            if(beats[i].aborted) `uvm_fatal("RESET","Stream interrupted by reset")
        end
    endtask
endclass

class axis_control_seq extends apb_register_seq;
    `uvm_object_utils(axis_control_seq)
    bit rectify, completion;
    function new(string name="axis_control_seq");
        super.new(name);
    endfunction
    task body();
        count=0; rejected=0; history.delete();
        if(!completion) begin
            check_reg(1,16,1);
            check_reg(1,4,rectify ? 6 : 2);
            check_reg(1,0,1);
            check_reg(0,8,1);
        end else begin
            check_reg(0,8,2);
            check_reg(0,12,3*(N*N-N+1));
            check_reg(0,20,1);
            check_reg(1,20,1);
            check_reg(0,8,0);
        end
    endtask
endclass
