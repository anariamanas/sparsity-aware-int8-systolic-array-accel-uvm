// All offsets are bytes. Register rights and field policies are distinct.
class accelerator_reg extends uvm_reg;
    `uvm_object_utils(accelerator_reg)
    function new(string name="accelerator_reg");
        super.new(name,32,UVM_NO_COVERAGE);
    endfunction
    function void add_bits(string field_name,int unsigned width,int unsigned lsb,
                           string policy,uvm_reg_data_t reset_value,bit changes=0);
        uvm_reg_field fld;
        fld=uvm_reg_field::type_id::create(field_name);
        fld.configure(this,width,lsb,policy,changes,reset_value,1,0,0);
    endfunction
endclass

class accelerator_regs extends uvm_reg_block;
    `uvm_object_utils(accelerator_regs)
    accelerator_reg ctrl, cfg, status_reg, skip_count, irq_enable, irq_status;
    accelerator_reg array_size, version_reg;
    function new(string name="accelerator_regs");
        super.new(name,UVM_NO_COVERAGE);
    endfunction
    function accelerator_reg make_reg(string reg_name);
        accelerator_reg rg;
        rg=accelerator_reg::type_id::create(reg_name);
        rg.configure(this);
        return rg;
    endfunction
    function void build();
        default_map=create_map("apb_map",0,4,UVM_LITTLE_ENDIAN,1);
        ctrl=make_reg("CTRL");
        ctrl.add_bits("start",1,0,"WO",0,1);
        cfg=make_reg("CONFIG");
        cfg.add_bits("mode",2,0,"RW",0);
        cfg.add_bits("relu_en",1,2,"RW",0);
        status_reg=make_reg("STATUS");
        status_reg.add_bits("busy",1,0,"RO",0,1);
        status_reg.add_bits("done_pending",1,1,"RO",0,1);
        status_reg.add_bits("error_pending",1,2,"RO",0,1);
        skip_count=make_reg("SKIP_COUNT");
        skip_count.add_bits("count",32,0,"RO",0,1);
        irq_enable=make_reg("IRQ_ENABLE");
        irq_enable.add_bits("done_en",1,0,"RW",0);
        irq_enable.add_bits("error_en",1,1,"RW",0);
        irq_status=make_reg("IRQ_STATUS");
        irq_status.add_bits("done",1,0,"W1C",0,1);
        irq_status.add_bits("weight_error",1,1,"W1C",0,1);
        array_size=make_reg("ARRAY_SIZE");
        array_size.add_bits("size",32,0,"RO",N);
        version_reg=make_reg("VERSION");
        version_reg.add_bits("minor",16,0,"RO",0);
        version_reg.add_bits("major",16,16,"RO",1);
        default_map.add_reg(ctrl,'h00,"WO");
        default_map.add_reg(cfg,'h04,"RW");
        default_map.add_reg(status_reg,'h08,"RO");
        default_map.add_reg(skip_count,'h0c,"RO");
        default_map.add_reg(irq_enable,'h10,"RW");
        default_map.add_reg(irq_status,'h14,"RW");
        default_map.add_reg(array_size,'h18,"RO");
        default_map.add_reg(version_reg,'h1c,"RO");
        lock_model();
    endfunction
endclass
