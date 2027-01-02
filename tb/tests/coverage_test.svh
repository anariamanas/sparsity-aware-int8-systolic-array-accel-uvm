// Cross all six configurations with dense, mixed and all-zero W and A.
class coverage_test extends scoreboard_test;
    `uvm_component_utils(coverage_test)
    function new(string name,uvm_component parent);
        super.new(name,parent);
    endfunction
    function bit [7:0] operand(int profile,int index_in_matrix);
        if(profile==2 || (profile==1 && index_in_matrix%3==0)) return 0;
        case(index_in_matrix%4)
            0: return 8'h80;
            1: return 8'hff;
            2: return 8'h01;
            default: return 8'h7f;
        endcase
    endfunction
    task exercise(int m,int relu,int wp,int ap);
        axis_packet_seq ws,xs,ys;
        job_control_seq launch_seq,finish_seq;
        logic [32*N-1:0] data;
        int length_rows;
        length_rows=(wp==0) ? 1 : (wp==1 ? 4 : 16);
        ws=axis_packet_seq::type_id::create("ws");
        xs=axis_packet_seq::type_id::create("xs");
        ys=axis_packet_seq::type_id::create("ys");
        launch_seq=job_control_seq::type_id::create("launch_seq");
        finish_seq=job_control_seq::type_id::create("finish_seq");
        launch_seq.settings={relu[0],m[1:0]};
        finish_seq.complete=1;
        for(int k=N-1;k>=0;k--) begin
            data='0;
            for(int c=0;c<N;c++) data[8*c+:8]=operand(wp,k*N+c);
            ws.add_beat(data,k==0,0);
        end
        for(int r=0;r<length_rows;r++) begin
            data='0;
            for(int k=0;k<N;k++) data[8*k+:8]=operand(ap,r*N+k);
            xs.add_beat(data,r==length_rows-1,0);
            ys.add_beat('0,0,wp==0 ? 0 : (r==length_rows-1 ? 4 : 1));
        end
        launch_seq.start(env.ctrl.sqr);
        fork
            ws.start(env.wa.sqr);
            xs.start(env.aa.sqr);
            ys.start(env.ya.sqr);
        join
        @(negedge bus.clk);
        if(bus.irq!==1) `uvm_fatal("IRQ","Missing completion")
        finish_seq.start(env.ctrl.sqr);
        if(bus.irq!==0 || results.valid!==0) `uvm_fatal("END","Unexpected IRQ or result")
    endtask
    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        wait(bus.rst_n===1'b1);
        for(int m=0;m<3;m++)
            for(int r=0;r<2;r++)
                for(int w=0;w<3;w++)
                    for(int a=0;a<3;a++) exercise(m,r,w,a);
        if(env.sb.jobs!=54 || env.sb.rows!=378 || env.sb.count_reads!=54)
            `uvm_fatal("TOTAL","Incomplete directed coverage run")
        `uvm_info("COV",$sformatf("COVERAGE PASS N=%0d jobs=54 rows=378",N),UVM_LOW)
        phase.drop_objection(this);
    endtask
endclass
