module formal_top(input clk, input rst, input en);
  wire [3:0] q;
  reg past_valid = 0;
  counter dut(.clk(clk), .rst(rst), .en(en), .q(q));
  always @(posedge clk) begin
    past_valid <= 1;
    if (past_valid) begin
      if ($past(rst)) assert(q == 0);
      else if ($past(en)) assert(q == ($past(q) + 4'd1));
      else assert(q == $past(q));
    end
  end
endmodule
