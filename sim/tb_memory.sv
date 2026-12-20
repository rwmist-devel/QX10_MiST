// Testbench for rtl/memory.sv with SDRAM_CLK = clk inverted and a CL2 SDRAM model
// (tAC 6 ns, tOH 2.7 ns, bursts of 1, delays of the pins): the CPU writes and reads bytes, the GDC writes
// words, and the video reads them back 8 words at a time (graph_rd) while the CPU
// keeps working. Every value read is compared with a copy of the memory.
`timescale 1ns/1ps
module tb;
reg clk = 0; always #7.8125 clk = ~clk;      // 64 MHz
reg clk_sys = 0; always @(posedge clk) clk_sys <= ~clk_sys;   // 32 MHz
parameter real D = 7.8125;           // delay of the chip clock: half a period = SDRAM_CLK inverted
reg sdclk = 0; always @(clk) sdclk <= #(D) clk;   // transport delay
// the chip sees the outputs of the FPGA TCO after they leave, and the FPGA sees the
// data of the chip TPD after it leaves
parameter real TCO = 3.0;
parameter real TPD = 1.0;
localparam real T = 15.625;

wire [12:0] A; wire [1:0] BA; wire nCS, nRAS, nCAS, nWE; wire [15:0] dq_o; wire dq_oe;
reg [15:0] q = 16'hxxxx; reg qen = 0;
wire [15:0] DQ = dq_oe ? dq_o : qen ? q : 16'hzzzz;

// SDRAM model
reg [15:0] mem [0:2097151];
reg [12:0] rowr [0:3];
function [20:0] ix(input [1:0] b, input [12:0] r, input [8:0] c); ix = {b, r[9:0], c}; endfunction
wire [12:0] A_c; wire [1:0] BA_c; wire nCS_c, nRAS_c, nCAS_c, nWE_c; wire [15:0] DQ_c;
assign #(TCO) {A_c, BA_c, nCS_c, nRAS_c, nCAS_c, nWE_c} = {A, BA, nCS, nRAS, nCAS, nWE};
assign #(TCO) DQ_c = DQ;
always @(posedge sdclk) if (!nCS_c) case ({nRAS_c,nCAS_c,nWE_c})
  3'b011: rowr[BA_c] <= A_c;
  3'b101: begin   // CL 2: data tAC after the first edge, held tOH after the second
      q <= #(T+6.0+TPD) mem[ix(BA_c, rowr[BA_c], A_c[8:0])];
      qen <= #(T+6.0+TPD) 1'b1;
      qen <= #(2*T+2.7+TPD) 1'b0;
    end
  3'b100: begin
      if (!A_c[11]) mem[ix(BA_c, rowr[BA_c], A_c[8:0])][7:0]  <= DQ_c[7:0];   // DQML = A11
      if (!A_c[12]) mem[ix(BA_c, rowr[BA_c], A_c[8:0])][15:8] <= DQ_c[15:8];  // DQMH = A12
    end
endcase

reg reset = 1;
reg cpu_rd = 0, cpu_wr = 0; reg [22:0] cpu_addr; reg [7:0] cpu_din; wire [7:0] cpu_dout;
reg graph_rd = 0; reg [22:4] graph_addr; wire [127:0] graph_dout; wire graph_valid;
reg gdc_rd = 0, gdc_wr = 0; reg [22:1] gdc_addr; reg [15:0] gdc_din; wire [15:0] gdc_dout; wire gdc_done;

memory dut(.clk(clk), .clk_sys(clk_sys), .reset(reset),
  .cpu_rd(cpu_rd), .cpu_wr(cpu_wr), .cpu_addr(cpu_addr), .cpu_din(cpu_din), .cpu_dout(cpu_dout),
  .graph_rd(graph_rd), .graph_addr(graph_addr), .graph_dout(graph_dout), .graph_valid(graph_valid),
  .glow_rd(1'b0), .glow_raddr(19'd0), .glow_valid(), .glow_wr(1'b0), .glow_waddr(20'd0), .glow_din(64'd0), .glow_done(),
  .font_rd(1'b0), .font_addr(23'd0), .font_dout(), .load_wr(1'b0), .load_addr(23'd0), .load_din(8'd0),
  .gdc_rd(gdc_rd), .gdc_wr(gdc_wr), .gdc_addr(gdc_addr), .gdc_din(gdc_din), .gdc_dout(gdc_dout), .gdc_done(gdc_done),
  .sdram_a(A), .sdram_ba(BA), .sdram_ncs(nCS), .sdram_nras(nRAS), .sdram_ncas(nCAS), .sdram_nwe(nWE),
  .sdram_dq_o(dq_o), .sdram_dq_oe(dq_oe), .sdram_dq_i(DQ));

reg [7:0] shadow [0:262143];   // 256 KB from address 0 (CPU) ...
reg [15:0] vshadow [0:4095];   // ... and 8 KB of video words at 0x40000
integer i, errs = 0, cpu_reads = 0, gdc_reads = 0, graph_reads = 0;

task cpu_write(input [17:0] a, input [7:0] d); begin
  @(posedge clk_sys); cpu_addr <= a; cpu_din <= d; cpu_wr <= 1; @(posedge clk_sys); cpu_wr <= 0;
  shadow[a] = d; repeat (6) @(posedge clk_sys); end endtask
task cpu_read(input [17:0] a); begin
  @(posedge clk_sys); cpu_addr <= a; cpu_rd <= 1; @(posedge clk_sys); cpu_rd <= 0;
  repeat (12) @(posedge clk_sys); cpu_reads = cpu_reads + 1;
  if (cpu_dout !== shadow[a]) begin errs = errs + 1; if (errs < 10) $display("CPU %h: %h != %h", a, cpu_dout, shadow[a]); end
  end endtask
task gdc_write(input [11:0] w, input [15:0] d); begin
  @(posedge clk_sys); gdc_addr <= 22'h20000 + w; gdc_din <= d; gdc_wr <= 1; @(posedge clk_sys); gdc_wr <= 0;
  wait (gdc_done); vshadow[w] = d; @(posedge clk_sys); end endtask
task gdc_read(input [11:0] w); begin
  @(posedge clk_sys); gdc_addr <= 22'h20000 + w; gdc_rd <= 1; @(posedge clk_sys); gdc_rd <= 0;
  wait (gdc_done); gdc_reads = gdc_reads + 1;
  if (gdc_dout !== vshadow[w]) begin errs = errs + 1; if (errs < 10) $display("GDC %h: %h != %h", w, gdc_dout, vshadow[w]); end
  @(posedge clk_sys); end endtask

// the video reads 8 words every 64 cycles of clk_sys, all the time
reg [8:0] gw = 0;
initial begin
  wait (!reset); wait (&dut.start);
  forever begin
    @(posedge clk_sys); graph_addr <= 19'h4000 + gw; graph_rd <= 1; @(posedge clk_sys); graph_rd <= 0;
    wait (graph_valid); graph_reads = graph_reads + 1;
    for (i = 0; i < 8; i = i + 1)
      if (vshadow[{gw, 3'd0} + i] !== 16'hxxxx && graph_dout[i*16 +: 16] !== vshadow[{gw, 3'd0} + i]) begin
        errs = errs + 1; if (errs < 10) $display("GRAPH %h+%0d: %h != %h", gw, i, graph_dout[i*16 +: 16], vshadow[{gw, 3'd0} + i]);
      end
    gw = gw + 1;
    repeat (60) @(posedge clk_sys);
  end
end

integer n;
initial begin
  for (i = 0; i < 4096; i = i + 1) vshadow[i] = 16'hxxxx;
  repeat (10) @(posedge clk); reset = 0;
  wait (&dut.start); repeat (10) @(posedge clk_sys);
  for (n = 0; n < 4096; n = n + 1) gdc_write(n, $random);
  for (n = 0; n < 1500; n = n + 1) begin
    case ($random & 3)
      0: cpu_write($random, $random);
      1: begin cpu_addr = $random; cpu_write(cpu_addr[17:0], $random); cpu_read(cpu_addr[17:0]); end
      2: gdc_read($random);
      3: gdc_write($random, $random);
    endcase
  end
  $display("cpu reads %0d, gdc reads %0d, video bursts %0d, errors %0d", cpu_reads, gdc_reads, graph_reads, errs);
  $finish;
end
endmodule
