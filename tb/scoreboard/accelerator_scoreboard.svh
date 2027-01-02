`uvm_analysis_imp_decl(_control)
`uvm_analysis_imp_decl(_weights)
`uvm_analysis_imp_decl(_inputs)
`uvm_analysis_imp_decl(_outputs)

// One well-framed job at a time. Require a completed skip read before reuse.
class accelerator_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(accelerator_scoreboard)
    uvm_analysis_imp_control #(apb_item,accelerator_scoreboard) control_in;
    uvm_analysis_imp_weights #(axis_item,accelerator_scoreboard) weights_in;
    uvm_analysis_imp_inputs #(axis_item,accelerator_scoreboard) acts_in;
    uvm_analysis_imp_outputs #(axis_item,accelerator_scoreboard) results_in;
    matrix_reference model;
    axis_item expected[$];
    bit [2:0] cfg;
    bit running, closed, awaiting_count;
    int loaded, launches, jobs, rows, count_reads;

    function new(string name,uvm_component parent);
        super.new(name,parent);
        control_in=new("control_in",this);
        weights_in=new("weights_in",this);
        acts_in=new("acts_in",this);
        results_in=new("results_in",this);
        model=new();
    endfunction

    function void write_control(apb_item tr);
        if(tr.err===1'b1) return;
        if(tr.err!==0) `uvm_fatal("CTRL","Unknown APB response")
        if(tr.wr && tr.strb[0]) begin
            if(tr.addr==4) cfg=tr.wdata[2:0];
            if(tr.addr==0 && tr.wdata[0]) begin
                if(running || awaiting_count || expected.size()!=0)
                    `uvm_fatal("ORDER","New job before previous checks completed")
                model.configure(cfg);
                launches++; running=1; closed=0; loaded=0;
            end
        end
        if(!tr.wr && tr.addr==12 && awaiting_count) begin
            if(tr.rdata!==model.skips)
                `uvm_fatal("SKIPS",$sformatf("job=%0d got=%0d expected=%0d",jobs,tr.rdata,model.skips))
            count_reads++; awaiting_count=0;
        end
    endfunction

    function void write_weights(axis_item tr);
        if(!running || loaded>=N || tr.last!==(loaded==N-1) ||
           $isunknown(tr.data[8*N-1:0]))
            `uvm_fatal("WEIGHT","Unexpected weight row, unknown data or TLAST")
        model.load_row(loaded,tr.data[8*N-1:0]);
        loaded++;
    endfunction

    function void write_inputs(axis_item tr);
        axis_item prediction;
        if(!running || loaded!=N || closed || $isunknown({tr.last,tr.data[8*N-1:0]}))
            `uvm_fatal("INPUT","Unexpected or unknown activation beat")
        prediction=new("prediction");
        prediction.data=model.predict(tr.data[8*N-1:0]);
        prediction.last=tr.last;
        expected.push_back(prediction);
        closed=tr.last;
    endfunction

    function void write_outputs(axis_item tr);
        axis_item pred;
        if(!running || expected.size()==0)
            `uvm_fatal("OUTPUT","Unexpected result")
        pred=expected.pop_front();
        if(tr.last!==pred.last || tr.data!==pred.data)
            `uvm_fatal("MISMATCH",$sformatf("job=%0d row_index=%0d got=%h last=%b expected=%h last=%b",
                       launches,rows,tr.data,tr.last,pred.data,pred.last))
        rows++;
        if(tr.last) begin
            jobs++; running=0; awaiting_count=1;
        end
    endfunction
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if(jobs==0 || running || awaiting_count || expected.size()!=0 ||
           launches!=jobs || count_reads!=jobs)
            `uvm_error("INCOMPLETE","Unfinished job, missing count or unmatched results")
    endfunction
endclass
