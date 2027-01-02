class apb_item extends uvm_sequence_item;
    `uvm_object_utils(apb_item)
    rand bit wr;
    rand bit [7:0] addr;
    rand bit [31:0] wdata;
    rand bit [3:0] strb;
    rand bit [2:0] prot;
    logic [31:0] rdata;
    logic err;
    bit aborted;
    constraint read_strobes { if (!wr) strb == 0; }
    function new(string name="apb_item");
        super.new(name);
    endfunction
endclass

class apb_sequencer extends uvm_sequencer #(apb_item);
    `uvm_component_utils(apb_sequencer)
    function new(string name, uvm_component parent);
        super.new(name,parent);
    endfunction
endclass
