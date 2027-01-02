// Plain SV objects with independent random streams for shape and traffic.
// Zero probabilities are specified in tenths, separately for A and W.
class random_job;
    rand bit [1:0] mode;
    rand bit rectify;
    rand bit [4:0] rows;
    rand bit [3:0] w_zero, a_zero;
    constraint valid_mode { mode <= 2; }
    constraint shape { rows >= 1; rows <= 16; }
    constraint density { w_zero <= 10; a_zero <= 10; }
endclass

class random_lane;
    rand bit [7:0] value;
    rand bit [3:0] roll;
    rand bit [1:0] gap;
    rand bit [2:0] stall;
    constraint nonzero { value != 0; }
    constraint uniform_roll { roll < 10; }
    constraint bounded_delay { gap <= 2; stall <= 5; }

    function bit [8*N-1:0] make_row(bit [3:0] zeros);
        bit [8*N-1:0] data;
        for(int lane=0;lane<N;lane++) begin
            if(this.randomize()!=1)
                `uvm_fatal("RAND","Lane randomization failed")
            data[8*lane+:8]=(roll<zeros) ? 8'h00 : value;
        end
        return data;
    endfunction
endclass
