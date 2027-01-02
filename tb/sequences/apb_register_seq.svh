class apb_register_seq extends uvm_sequence #(apb_item);
    `uvm_object_utils(apb_register_seq)
    int count, rejected;
    apb_item history[$];
    function new(string name="apb_register_seq");
        super.new(name);
    endfunction

    task check_reg(bit wr, bit [7:0] addr, bit [31:0] value,
                   bit expect_err=0, bit [3:0] mask=4'hf);
        apb_item tr;
        tr=apb_item::type_id::create("req_apb");
        start_item(tr);
        tr.wr=wr; tr.addr=addr; tr.wdata=wr ? value : 0;
        tr.strb=wr ? mask : 0; tr.prot=count[2:0];
        finish_item(tr);
        if(tr.aborted || tr.err!==expect_err ||
           (!wr && !expect_err && tr.rdata!==value))
            `uvm_fatal("REG",$sformatf("addr=%h wr=%b data=%h expected=%h err=%b expected_err=%b",
                       addr,wr,tr.rdata,value,tr.err,expect_err))
        history.push_back(tr);
        count++;
        if(expect_err) rejected++;
    endtask

    task body();
        count=0; rejected=0; history.delete();
        check_reg(0,24,N); check_reg(0,28,32'h00010000);
        for(int i=4;i<=20;i+=4) check_reg(0,i[7:0],0);
        check_reg(0,0,0,1);
        check_reg(1,8,1,1); check_reg(1,12,1,1);
        check_reg(1,24,1,1); check_reg(1,28,1,1);
        check_reg(0,32,0,1); check_reg(1,5,0,1);
        for(int i=0;i<7;i++) if(i!=3) begin
            check_reg(1,4,i); check_reg(0,4,i);
        end
        check_reg(1,4,3,1); check_reg(0,4,6);
        for(int i=0;i<16;i++) begin
            check_reg(1,4,1);
            check_reg(1,4,6,0,i[3:0]);
            check_reg(0,4,i[0] ? 6 : 1);
        end
        check_reg(1,16,1); check_reg(0,16,1);
        check_reg(1,0,1,0,14); check_reg(0,8,0);
        check_reg(1,0,1); check_reg(0,8,1);
        check_reg(1,0,1,1); check_reg(1,4,0,1); check_reg(0,4,6);
    endtask
endclass
class apb_completion_seq extends apb_register_seq;
    `uvm_object_utils(apb_completion_seq)
    function new(string name="apb_completion_seq");
        super.new(name);
    endfunction
    task body();
        count=0; rejected=0; history.delete();
        check_reg(0,8,2); check_reg(0,12,N*N); check_reg(0,20,1);
        check_reg(1,20,1); check_reg(0,20,0); check_reg(0,8,0);
    endtask
endclass
