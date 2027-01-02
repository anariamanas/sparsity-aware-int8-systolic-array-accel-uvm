// Passive pin monitor. Each bin counts completed transfers, including
// intentional error responses. Reset preserves accumulated test coverage.
module apb_coverage #(parameter N=4)(
    input wire PCLK, PRESETn, PSEL, PENABLE, PWRITE, PREADY, PSLVERR,
    input wire [7:0] PADDR,
    input wire [3:0] PSTRB,
    input wire [2:0] PPROT,
    input wire [31:0] PWDATA, PRDATA,
    input wire busy, done, irq, start
);
    integer hits[0:63];
    integer i;
    initial for(i=0;i<64;i=i+1) hits[i]=0;

    task automatic hit(input integer idx);
        hits[idx]=hits[idx]+1;
    endtask

    always @(posedge PCLK) begin
        if(PRESETn && PSEL && PENABLE && PREADY) begin
            // Address x direction, including prohibited accesses.
            if(PADDR<=28 && PADDR[1:0]==0) hit({28'd0,PADDR[4:2],PWRITE});
            if(PSLVERR) begin
                if(PADDR[1:0]!=0) hit(46);
                else if(PADDR>28) hit(47);
                else if(!PWRITE && PADDR==0) hit(48);
                else if(PWRITE && (PADDR==8 || PADDR==12 ||
                                   PADDR==24 || PADDR==28)) hit(49);
                else if(PWRITE && PADDR==4 && PSTRB[0] && PWDATA[1:0]==3) hit(50);
                else if(PWRITE && busy && PSTRB[0] &&
                        (PADDR==4 || (PADDR==0 && PWDATA[0]))) hit(51);
            end else begin
                if(PWRITE && PADDR==4) begin
                    hit(16+{28'd0,PSTRB});
                    hit(32+{29'd0,PPROT});
                    if(PSTRB[0] && PWDATA[1:0]!=3)
                        hit(40+{29'd0,PWDATA[1:0],PWDATA[2]});
                end
                if(PWRITE && PADDR==16 && PSTRB[0]) hit(52+{30'd0,PWDATA[1:0]});
                if(start) hit(56);
                if(PWRITE && PADDR==0 && !PSTRB[0] && PWDATA[0] && !start) hit(57);
                if(!PWRITE && PADDR==8 && PRDATA[0]) hit(58);
                if(!PWRITE && PADDR==12 && PRDATA!=0) hit(59);
                if(!PWRITE && PADDR==20) begin
                    if(PRDATA[1:0]!=0 && !irq) hit(60);
                    if(PRDATA[1:0]!=0 && irq) hit(61);
                    if(PRDATA[1:0]==3) hit(62);
                end
                if(PWRITE && PADDR==20 && PSTRB[0] && PWDATA[0] && done) hit(63);
            end
        end
    end

    task automatic report;
        integer fd, idx, covered;
        string label_text;
        begin
            fd=$fopen($sformatf("results/simulation/apb%0d.csv",N),"w");
            if(fd==0) $fatal(1,"Cannot write APB coverage");
            $fdisplay(fd,"bin,hits");
            covered=0;
            for(idx=0;idx<64;idx=idx+1) begin
                if(idx<16 && idx[0]) label_text=$sformatf("offset_%02x_write",4*(idx/2));
                else if(idx<16) label_text=$sformatf("offset_%02x_read",4*(idx/2));
                else if(idx<32) label_text=$sformatf("config_strb_%04b",idx[3:0]);
                else if(idx<40) label_text=$sformatf("config_prot_%03b",idx[2:0]);
                else if(idx<46) label_text=$sformatf("mode_%0d_relu_%0d",(idx-40)/2,idx[0]);
                else if(idx>=52 && idx<56) label_text=$sformatf("irq_mask_%02b",idx[1:0]);
                else case(idx)
                    46: label_text="error_unaligned";
                    47: label_text="error_unmapped";
                    48: label_text="error_read_ctrl";
                    49: label_text="error_write_readonly";
                    50: label_text="error_reserved_mode";
                    51: label_text="error_busy";
                    56: label_text="start_accepted";
                    57: label_text="start_byte_disabled";
                    58: label_text="busy_read";
                    59: label_text="nonzero_snapshot";
                    60: label_text="pending_masked";
                    61: label_text="pending_enabled";
                    62: label_text="both_pending";
                    63: label_text="done_clear_collision";
                    default: $fatal(1,"Missing bin label");
                endcase
                $fdisplay(fd,"%s,%0d",label_text,hits[idx]);
                if(hits[idx]>0) covered=covered+1;
                else $display("MISS APB %s",label_text);
            end
            $fclose(fd);
            $display("APB coverage N=%0d bins=%0d/64",N,covered);
            if(covered!=64) $fatal(1,"Incomplete APB coverage");
        end
    endtask
endmodule
