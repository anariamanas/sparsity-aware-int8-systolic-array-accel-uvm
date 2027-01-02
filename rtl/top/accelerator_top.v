// APB and all three streams share PCLK and PRESETn.
module accelerator_top #(parameter N=4)(
    input wire PCLK, PRESETn,
    input wire [7:0] PADDR,
    input wire PSEL, PENABLE, PWRITE,
    input wire [31:0] PWDATA,
    input wire [3:0] PSTRB,
    input wire [2:0] PPROT,
    output wire [31:0] PRDATA,
    output wire PREADY, PSLVERR, irq,
    input wire [8*N-1:0] s_axis_w_tdata, s_axis_a_tdata,
    input wire s_axis_w_tvalid, s_axis_w_tlast,
    output wire s_axis_w_tready,
    input wire s_axis_a_tvalid, s_axis_a_tlast,
    output wire s_axis_a_tready,
    output wire [32*N-1:0] m_axis_y_tdata,
    output wire m_axis_y_tvalid, m_axis_y_tlast,
    input wire m_axis_y_tready
);
    wire start, relu_en, busy, done, weight_error;
    wire [1:0] mode;
    wire [31:0] skip_count;

    apb_control #(.N(N)) control(
        .PCLK(PCLK), .PRESETn(PRESETn), .PADDR(PADDR),
        .PSEL(PSEL), .PENABLE(PENABLE), .PWRITE(PWRITE),
        .PWDATA(PWDATA), .PSTRB(PSTRB), .PPROT(PPROT),
        .PRDATA(PRDATA), .PREADY(PREADY), .PSLVERR(PSLVERR),
        .start(start), .mode(mode), .relu_en(relu_en), .irq(irq),
        .busy(busy), .done(done), .weight_error(weight_error),
        .skip_count(skip_count)
    );
    array_axis #(.N(N)) datapath(
        .clk(PCLK), .rst_n(PRESETn), .start(start),
        .mode(mode), .relu_en(relu_en), .busy(busy), .done(done),
        .weight_error(weight_error), .skip_count(skip_count),
        .s_axis_w_tdata(s_axis_w_tdata), .s_axis_w_tvalid(s_axis_w_tvalid),
        .s_axis_w_tready(s_axis_w_tready), .s_axis_w_tlast(s_axis_w_tlast),
        .s_axis_a_tdata(s_axis_a_tdata), .s_axis_a_tvalid(s_axis_a_tvalid),
        .s_axis_a_tready(s_axis_a_tready), .s_axis_a_tlast(s_axis_a_tlast),
        .m_axis_y_tdata(m_axis_y_tdata), .m_axis_y_tvalid(m_axis_y_tvalid),
        .m_axis_y_tready(m_axis_y_tready), .m_axis_y_tlast(m_axis_y_tlast)
    );
endmodule
