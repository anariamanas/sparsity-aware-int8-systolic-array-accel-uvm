// Pin-only checker for the zero-wait APB4 control peripheral.
module apb_control_sva #(parameter N=4)(
    input wire PCLK, PRESETn, PSEL, PENABLE, PWRITE, PREADY, PSLVERR,
    input wire [7:0] PADDR,
    input wire [31:0] PWDATA, PRDATA, skip_count,
    input wire [3:0] PSTRB,
    input wire [2:0] PPROT,
    input wire busy, done, weight_error, start, irq, relu_en,
    input wire [1:0] mode
);
    wire setup = PSEL && !PENABLE;
    wire access_cycle = PSEL && PENABLE;
    wire write_byte = access_cycle && PWRITE && PSTRB[0];
    wire launch = write_byte && PADDR==0 && PWDATA[0] && !busy;

    // Requester checks. PENABLE can also belong to another slave.
    setup_access: assert property (@(posedge PCLK) disable iff (!PRESETn)
        setup |=> access_cycle);
    access_origin: assert property (@(posedge PCLK) disable iff (!PRESETn)
        access_cycle |-> $past(PRESETn && setup));
    stable_control: assert property (@(posedge PCLK) disable iff (!PRESETn)
        setup |=> $stable({PADDR,PWRITE,PPROT,PSTRB}));
    stable_write: assert property (@(posedge PCLK) disable iff (!PRESETn)
        setup && PWRITE |=> $stable(PWDATA));
    read_strobes: assert property (@(posedge PCLK) disable iff (!PRESETn)
        PSEL && !PWRITE |-> PSTRB==0);
    end_access: assert property (@(posedge PCLK) disable iff (!PRESETn)
        access_cycle && PREADY |=> !PENABLE);

    // Reference state uses sampled requests and external events only.
    logic [2:0] cfg;
    logic [1:0] mask, flags;
    logic [31:0] snapshot;
    logic prev_error;
    wire cfg_ok = !busy && PWDATA[1:0]!=3;
    always @(posedge PCLK or negedge PRESETn) begin
        if(!PRESETn) begin
            cfg<=0; mask<=0; flags<=0; snapshot<=0; prev_error<=0;
        end else begin
            if(write_byte && PADDR==4 && cfg_ok) cfg<=PWDATA[2:0];
            if(write_byte && PADDR==16) mask<=PWDATA[1:0];
            if(write_byte && PADDR==20) begin
                if(PWDATA[0]) flags[0]<=0;
                if(PWDATA[1]) flags[1]<=0;
            end
            if(done) begin
                flags[0]<=1;
                snapshot<=skip_count;
            end
            if(weight_error && !prev_error) flags[1]<=1;
            prev_error<=weight_error;
        end
    end

    logic [31:0] expected_data;
    always @(*) begin
        case(PADDR)
            4:  expected_data={29'd0,cfg};
            8:  expected_data={29'd0,flags,busy};
            12: expected_data=snapshot;
            16: expected_data={30'd0,mask};
            20: expected_data={30'd0,flags};
            24: expected_data=N;
            28: expected_data=32'h00010000;
            default: expected_data=0;
        endcase
    end
    wire readable = PADDR[1:0]==0 && PADDR>=4 && PADDR<=28;
    wire writable = (PADDR==0 && !(PSTRB[0] && busy && PWDATA[0])) ||
                    (PADDR==4 && (!PSTRB[0] || cfg_ok)) ||
                    PADDR==16 || PADDR==20;
    wire reject = access_cycle && !(PWRITE ? writable : readable);

    reset_outputs: assert property (@(posedge PCLK)
        !PRESETn |-> !start && !irq && !PSLVERR && !relu_en && mode==0);
    zero_wait: assert property (@(posedge PCLK) disable iff (!PRESETn)
        access_cycle |-> PREADY);
    error_response: assert property (@(posedge PCLK) disable iff (!PRESETn)
        PSLVERR==reject);
    launch_contract: assert property (@(posedge PCLK) disable iff (!PRESETn)
        start==launch);
    configuration: assert property (@(posedge PCLK) disable iff (!PRESETn)
        {relu_en,mode}==cfg);
    interrupt_line: assert property (@(posedge PCLK) disable iff (!PRESETn)
        irq==(|(flags & mask)));
    readback: assert property (@(posedge PCLK) disable iff (!PRESETn)
        access_cycle && !PWRITE |-> PRDATA==expected_data);
endmodule
