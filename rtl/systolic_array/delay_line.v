// Delay a packed data + control word by D enabled edges. D=0 is a wire.
module delay_line #(parameter WIDTH=10, D=1)(
    input wire clk, rst_n, advance,
    input wire [WIDTH-1:0] din,
    output wire [WIDTH-1:0] dout
);
    wire [WIDTH-1:0] stage [0:D];
    assign stage[0] = din;
    genvar i;
    generate for(i=0;i<D;i=i+1) begin: pipe
        reg [WIDTH-1:0] q;
        always @(posedge clk or negedge rst_n)
            if(!rst_n) q <= 0;
            else if(advance) q <= stage[i];
        assign stage[i+1] = q;
    end endgenerate
    assign dout = stage[D];
endmodule
