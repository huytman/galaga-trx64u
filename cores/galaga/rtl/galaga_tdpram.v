// galaga_tdpram: true dual-port block RAM, one clock per port. Behaviour of the altsyncram in the MiSTer core's
// dpram.vhd: registered address, unregistered output, a port reads the NEW data it writes, zero at power-up.
`default_nettype none
module galaga_tdpram #(
    parameter AW = 8,
    parameter DW = 8
) (
    input  wire          clk_a,
    input  wire          en_a,
    input  wire          we_a,
    input  wire [AW-1:0] addr_a,
    input  wire [DW-1:0] d_a,
    output reg  [DW-1:0] q_a,
    input  wire          clk_b,
    input  wire          en_b,
    input  wire          we_b,
    input  wire [AW-1:0] addr_b,
    input  wire [DW-1:0] d_b,
    output reg  [DW-1:0] q_b
);
    /* verilator lint_off MULTIDRIVEN */
    (* ram_style = "block" *) reg [DW-1:0] ram [0:(1<<AW)-1];
    /* verilator lint_on MULTIDRIVEN */
    integer i;
    initial begin
        for (i = 0; i < (1<<AW); i = i + 1) ram[i] = {DW{1'b0}};
        q_a = {DW{1'b0}};
        q_b = {DW{1'b0}};
    end

    always @(posedge clk_a) if (en_a) begin
        if (we_a) begin ram[addr_a] <= d_a; q_a <= d_a; end
        else q_a <= ram[addr_a];
    end

    always @(posedge clk_b) if (en_b) begin
        if (we_b) begin ram[addr_b] <= d_b; q_b <= d_b; end
        else q_b <= ram[addr_b];
    end
endmodule
`default_nettype wire
