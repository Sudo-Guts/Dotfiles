module tb;
  reg clk = 0, rst = 1, en = 0;
  wire [3:0] q;
  reg [3:0] expected = 0;
  counter dut(.clk(clk), .rst(rst), .en(en), .q(q));
  always #5 clk = ~clk;
  integer i;
  initial begin
    $dumpfile("counter.vcd");
    $dumpvars(0, tb);
    for (i = 0; i < 24; i = i + 1) begin
      @(negedge clk);
      rst = (i == 0 || i == 13);
      en = (i % 3 != 1);
      @(posedge clk);
      if (rst) expected = 0;
      else if (en) expected = expected + 1;
      #1;
      if (q !== expected) $fatal(1, "COUNTER FAIL");
    end
    $display("COUNTER PASS");
    $finish;
  end
endmodule
