// Dense arithmetic is independent of the skip policy. N is the package size.
class matrix_reference;
    logic [8*N-1:0] matrix[0:N-1];
    logic [2:0] settings;
    int unsigned skips;

    function void configure(logic [2:0] value);
        settings=value;
        skips=0;
    endfunction
    function void load_row(int index_in_packet,logic [8*N-1:0] data);
        matrix[N-1-index_in_packet]=data;
    endfunction
    function automatic logic [32*N-1:0] predict(logic [8*N-1:0] data);
        logic [32*N-1:0] answer;
        logic signed [31:0] a,w,total;
        for(int c=0;c<N;c++) begin
            total=0;
            for(int k=0;k<N;k++) begin
                a=$signed(data[8*k+:8]);
                w=$signed(matrix[k][8*c+:8]);
                total=total+a*w;
                case(settings[1:0])
                    1: if(w==0) skips++;
                    2: if(w==0 || a==0) skips++;
                    default: ;
                endcase
            end
            answer[32*c+:32]=(settings[2] && total<0) ? 32'd0 : total;
        end
        return answer;
    endfunction
endclass
