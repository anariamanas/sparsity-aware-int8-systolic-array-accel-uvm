class apb_reg_adapter extends uvm_reg_adapter;
    `uvm_object_utils(apb_reg_adapter)
    function new(string name="apb_reg_adapter");
        super.new(name);
        supports_byte_enable=1;
        provides_responses=0; // The driver updates the original item.
    endfunction

    virtual function uvm_sequence_item reg2bus(const ref uvm_reg_bus_op rw);
        apb_item tr;
        tr=apb_item::type_id::create("ral_apb");
        tr.addr=rw.addr[7:0];
        tr.wr=(rw.kind==UVM_WRITE);
        tr.strb=tr.wr ? rw.byte_en[3:0] : 0;
        tr.wdata=tr.wr ? rw.data[31:0] : 0;
        tr.prot=0;
        return tr;
    endfunction
    virtual function void bus2reg(uvm_sequence_item bus_item,ref uvm_reg_bus_op rw);
        apb_item tr;
        if(!$cast(tr,bus_item)) begin
            `uvm_fatal("ADAPTER","Expected apb_item")
            return;
        end
        rw.kind=tr.wr ? UVM_WRITE : UVM_READ;
        rw.addr=tr.addr;
        rw.data=tr.wr ? tr.wdata : tr.rdata;
        rw.byte_en=tr.wr ? tr.strb : 4'hf;
        rw.status=(tr.aborted || tr.err!==0) ? UVM_NOT_OK : UVM_IS_OK;
    endfunction
endclass
