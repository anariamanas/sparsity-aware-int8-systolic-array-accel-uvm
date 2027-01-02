// Input beats use the low 8*N bits. Output beats use all 32*N bits.
class axis_item extends uvm_sequence_item;
    `uvm_object_utils(axis_item)
    logic [32*N-1:0] data;
    logic last;
    int unsigned delay_cycles;
    bit aborted;
    function new(string name="axis_item");
        super.new(name);
    endfunction
endclass

class axis_sequencer extends uvm_sequencer #(axis_item);
    `uvm_component_utils(axis_sequencer)
    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
endclass
