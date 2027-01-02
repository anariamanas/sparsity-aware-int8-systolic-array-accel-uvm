`timescale 1ns/1ps
module apb_tb #(parameter N=4);
    bit PCLK, PRESETn, PSEL, PENABLE, PWRITE, busy, done, weight_error;
    bit [7:0] PADDR;
    bit [31:0] PWDATA, skip_count;
    bit [3:0] PSTRB;
    bit [2:0] PPROT;
    wire PREADY, PSLVERR, start, irq, relu_en;
    wire [1:0] mode;
    wire [31:0] PRDATA;
    integer transfers=0, errors=0, starts=0;
    apb_control #(.N(N)) dut(.*);
    apb_control_sva #(.N(N)) checks(.*);
    apb_coverage #(.N(N)) cov(.*);
    always #5 PCLK=!PCLK;
    always @(posedge PCLK) if(start) starts=starts+1;

    // Enter and return on falling edges, allowing consecutive transfers.
    task automatic txn(input bit wr, input bit [7:0] addr,
                       input bit [31:0] data, input bit [3:0] strb,
                       input bit err, input bit launch, input bit collide);
        begin
            PSEL=1; PENABLE=0; PWRITE=wr; PADDR=addr;
            PWDATA=wr ? data : 0; PSTRB=wr ? strb : 0;
            #1;
            if(PSLVERR || start) $fatal(1,"setup side effect");
            @(negedge PCLK);
            PENABLE=1;
            if(collide) done=1;
            #1;
            if(!PREADY || PSLVERR!==err || start!==launch)
                $fatal(1,"transfer %0d addr=%h err=%b start=%b",transfers,addr,PSLVERR,start);
            if(!wr && PRDATA!==data)
                $fatal(1,"addr=%h expected=%h actual=%h",addr,data,PRDATA);
            @(negedge PCLK);
            PSEL=0; PENABLE=0; done=0;
            transfers=transfers+1;
            if(err) errors=errors+1;
        end
    endtask
    task automatic rd(input bit [7:0] addr, input bit [31:0] expected);
        txn(0,addr,expected,0,0,0,0);
    endtask
    task automatic wr32(input bit [7:0] addr, input bit [31:0] data);
        txn(1,addr,data,15,0,0,0);
    endtask

    integer i;
    initial begin
        repeat(3) @(negedge PCLK);
        PRESETn=1;
        rd(4,0); rd(8,0); rd(12,0); rd(16,0); rd(20,0);
        rd(24,N); rd(28,32'h00010000);
        txn(0,0,0,0,1,0,0);
        txn(1,8,1,15,1,0,0); txn(1,12,1,15,1,0,0);
        txn(1,24,1,15,1,0,0); txn(1,28,1,15,1,0,0);
        txn(1,5,1,15,1,0,0); txn(0,8'h20,0,0,1,0,0);
        txn(1,8'hfc,1,15,1,0,0);
        // Exercise every legal mode with and without ReLU, plus all IRQ masks.
        for(i=0;i<7;i=i+1) if(i!=3) begin
            wr32(4,i); rd(4,i);
        end
        for(i=0;i<4;i=i+1) begin
            wr32(16,i); rd(16,i);
        end
        wr32(16,0);
        for(i=0;i<16;i=i+1) begin
            PPROT=i[2:0];
            wr32(4,1);
            txn(1,4,32'hfffffffe,i[3:0],0,0,0);
            rd(4,i[0] ? 6 : 1);
        end
        txn(1,4,3,1,1,0,0); rd(4,6);
        if({relu_en,mode}!==3'b110) $fatal(1,"config");
        txn(1,0,1,14,0,0,0); wr32(0,0);
        txn(1,0,1,1,0,1,0);
        busy=1; rd(8,1);
        txn(1,0,1,1,1,0,0); txn(1,4,0,15,1,0,0);
        rd(4,6);
        if(starts!=1) $fatal(1,"start count");
        weight_error=1;
        @(negedge PCLK);
        rd(8,5); rd(20,2);
        if(irq) $fatal(1,"masked interrupt");
        wr32(16,2); rd(16,2);
        if(!irq) $fatal(1,"error IRQ");
        txn(1,20,2,14,0,0,0); rd(20,2);
        wr32(20,2); rd(20,0);
        if(irq) $fatal(1,"level retrigger");
        weight_error=0; skip_count=32'h81234567;
        rd(12,0);
        busy=0; done=1;
        @(negedge PCLK);
        done=0; skip_count=0;
        rd(8,2); rd(12,32'h81234567);
        if(irq) $fatal(1,"done masked");
        wr32(16,3);
        if(!irq) $fatal(1,"done IRQ");
        weight_error=1;
        @(negedge PCLK);
        rd(20,3); wr32(20,1); rd(20,2);
        skip_count=99;
        txn(1,20,3,1,0,0,1);
        rd(20,1); rd(12,99);
        wr32(20,1); rd(8,0);
        if(irq) $fatal(1,"clear");
        PRESETn=0; weight_error=0;
        #1;
        if(irq || start || mode!=0 || relu_en) $fatal(1,"reset");
        @(negedge PCLK);
        PRESETn=1; rd(12,0); rd(16,0); rd(20,0);
        cov.report();
        $display("PASS APB N=%0d transfers=%0d expected_errors=%0d starts=%0d",N,transfers,errors,starts);
        $finish;
    end
endmodule
