`timescale 1ns/1ps
module uvm_top_tb;
    import uvm_pkg::*;
    import accelerator_pkg::*;
    bit clk, rst_n;
    always #5 clk=!clk;
    initial begin
        repeat(5) @(negedge clk);
        rst_n=1;
    end
    initial begin
        if ($test$plusargs("RANDOM_MATRIX_TEST") || $test$plusargs("COVERAGE_TEST")) #500000;
        else #10000;
        $fatal(1,"UVM test timeout");
    end
    apb_if bus(clk,rst_n);
    axis_if #(8*N) weights(clk,rst_n);
    axis_if #(8*N) acts(clk,rst_n);
    axis_if #(32*N) results(clk,rst_n);
    accelerator_top #(.N(N)) dut(
        .PCLK(clk), .PRESETn(rst_n), .PADDR(bus.addr),
        .PSEL(bus.sel), .PENABLE(bus.enable), .PWRITE(bus.write),
        .PWDATA(bus.wdata), .PSTRB(bus.strb), .PPROT(bus.prot),
        .PRDATA(bus.rdata), .PREADY(bus.ready), .PSLVERR(bus.slverr), .irq(bus.irq),
        .s_axis_w_tdata(weights.data), .s_axis_w_tvalid(weights.valid),
        .s_axis_w_tready(weights.ready), .s_axis_w_tlast(weights.last),
        .s_axis_a_tdata(acts.data), .s_axis_a_tvalid(acts.valid),
        .s_axis_a_tready(acts.ready), .s_axis_a_tlast(acts.last),
        .m_axis_y_tdata(results.data), .m_axis_y_tvalid(results.valid),
        .m_axis_y_tready(results.ready), .m_axis_y_tlast(results.last)
    );
    initial begin
        uvm_config_db#(apb_vif_t)::set(null,"uvm_test_top","apb",bus);
        uvm_config_db#(input_vif_t)::set(null,"uvm_test_top","weights",weights);
        uvm_config_db#(input_vif_t)::set(null,"uvm_test_top","acts",acts);
        uvm_config_db#(output_vif_t)::set(null,"uvm_test_top","results",results);
        if ($test$plusargs("APB_AGENT_TEST")) run_test("apb_agent_test");
        else if ($test$plusargs("AXIS_AGENT_TEST")) run_test("axis_agent_test");
        else if ($test$plusargs("SCOREBOARD_TEST")) run_test("scoreboard_test");
        else if ($test$plusargs("RAL_TEST")) run_test("ral_test");
        else if ($test$plusargs("RANDOM_MATRIX_TEST")) run_test("random_matrix_test");
        else if ($test$plusargs("COVERAGE_TEST")) run_test("coverage_test");
        else run_test("interface_test");
    end
endmodule
