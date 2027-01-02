// Same clock and active-low reset as array_axis. PADDR is a local byte offset.
module apb_control #(parameter N=4)(
    input wire PCLK, PRESETn,
    input wire [7:0] PADDR,
    input wire PSEL, PENABLE, PWRITE,
    input wire [31:0] PWDATA,
    input wire [3:0] PSTRB,
    input wire [2:0] PPROT,
    output reg [31:0] PRDATA,
    output wire PREADY, PSLVERR,
    input wire busy, done, weight_error,
    input wire [31:0] skip_count,
    output wire start, irq,
    output reg [1:0] mode,
    output reg relu_en
);
    localparam [7:0] CTRL=8'h00, CONFIG_REG=8'h04, STATUS=8'h08,
                     SKIPS=8'h0c, IRQ_ENABLE=8'h10, IRQ_STATUS=8'h14,
                     ARRAY_SIZE=8'h18, VERSION=8'h1c;
    reg [1:0] enables, pending;
    reg error_q, illegal;
    reg [31:0] completed_skips;
    // PPROT is accepted without access restrictions.
    assign PREADY = 1'b1;
    wire access_phase = PRESETn && PSEL && PENABLE;
    assign PSLVERR = access_phase && illegal;
    wire write_low = access_phase && PWRITE && PSTRB[0] && !illegal;
    // Sample directly on the transfer edge so busy is visible immediately.
    assign start = write_low && PADDR==CTRL && PWDATA[0];
    wire [1:0] clear_bits = (write_low && PADDR==IRQ_STATUS) ? PWDATA[1:0] : 2'b00;
    wire [1:0] events = {weight_error && !error_q, done};
    assign irq = |(pending & enables);

    always @(*) begin
        PRDATA = 32'd0;
        illegal = 1'b0;
        case (PADDR)
            CTRL: illegal = !PWRITE || (busy && PSTRB[0] && PWDATA[0]);
            CONFIG_REG: begin
                PRDATA = {29'd0,relu_en,mode};
                illegal = PWRITE && PSTRB[0] && (busy || PWDATA[1:0]==2'b11);
            end
            STATUS: begin
                PRDATA = {29'd0,pending,busy};
                illegal = PWRITE;
            end
            SKIPS: begin
                PRDATA = completed_skips;
                illegal = PWRITE;
            end
            IRQ_ENABLE: PRDATA = {30'd0,enables};
            IRQ_STATUS: PRDATA = {30'd0,pending};
            ARRAY_SIZE: begin
                PRDATA = N;
                illegal = PWRITE;
            end
            VERSION: begin
                PRDATA = 32'h0001_0000;
                illegal = PWRITE;
            end
            default: illegal = 1'b1;
        endcase
    end

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            mode <= 0;
            relu_en <= 0;
            enables <= 0;
            pending <= 0;
            completed_skips <= 0;
            error_q <= 0;
        end else begin
            if (write_low && PADDR==CONFIG_REG) begin
                mode <= PWDATA[1:0];
                relu_en <= PWDATA[2];
            end
            if (write_low && PADDR==IRQ_ENABLE) enables <= PWDATA[1:0];
            error_q <= weight_error;
            pending <= (pending & ~clear_bits) | events;
            if (done) completed_skips <= skip_count;
        end
    end
endmodule
