// Reuse the scoreboard's analysis implementation declarations.
// This subscriber sees only completed bus transfers and sampled stall counts.
class uvm_job_coverage extends uvm_component;
    `uvm_component_utils(uvm_job_coverage)
    uvm_analysis_imp_control #(apb_item,uvm_job_coverage) control_in;
    uvm_analysis_imp_weights #(axis_item,uvm_job_coverage) weights_in;
    uvm_analysis_imp_inputs #(axis_item,uvm_job_coverage) acts_in;
    uvm_analysis_imp_outputs #(axis_item,uvm_job_coverage) results_in;
    axis_monitor sink_mon;
    int cfg, selected, weights, rows, outputs, wz, az, wm, am, signs;
    int stalls0, last0;
    bit collecting, finished;
    function new(string name,uvm_component parent);
        super.new(name,parent);
        control_in=new("control_in",this);
        weights_in=new("weights_in",this);
        acts_in=new("acts_in",this);
        results_in=new("results_in",this);
    endfunction
    function int corner_mask(bit [7:0] v);
        case(v)
            8'h80: return 1;
            8'hff: return 2;
            8'h00: return 4;
            8'h01: return 8;
            8'h7f: return 16;
            default: return 0;
        endcase
    endfunction
    function void write_control(apb_item tr);
        if(tr.err!==0) return;
        if(tr.wr && tr.strb[0] && tr.addr==4) cfg=tr.wdata[2:0];
        if(tr.wr && tr.strb[0] && tr.addr==0 && tr.wdata[0]) begin
            selected=cfg; collecting=1; finished=0;
            weights=0; rows=0; outputs=0; wz=0; az=0; wm=0; am=0; signs=0;
            stalls0=sink_mon.stalls; last0=sink_mon.last_stalls;
        end
        if(collecting && !tr.wr && tr.addr==12 && finished) begin
            if(weights!=N || rows!=outputs || rows==0)
                `uvm_fatal("COV","Incomplete observed packet")
            $display("COV_JOB,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                N,selected,rows,wz,az,wm,am,signs,sink_mon.stalls-stalls0,
                sink_mon.last_stalls-last0,tr.rdata);
            collecting=0;
        end
    endfunction
    function void write_weights(axis_item tr);
        weights++;
        for(int c=0;c<N;c++) begin
            if(tr.data[8*c+:8]==0) wz++;
            wm=wm | corner_mask(tr.data[8*c+:8]);
        end
    endfunction
    function void write_inputs(axis_item tr);
        rows++;
        for(int c=0;c<N;c++) begin
            if(tr.data[8*c+:8]==0) az++;
            am=am | corner_mask(tr.data[8*c+:8]);
        end
    endfunction
    function void write_outputs(axis_item tr);
        outputs++;
        finished=tr.last;
        for(int c=0;c<N;c++) begin
            if(tr.data[32*c+31]) signs=signs | 1;
            else if(tr.data[32*c+:32]==0) signs=signs | 2;
            else signs=signs | 4;
        end
    endfunction
endclass
