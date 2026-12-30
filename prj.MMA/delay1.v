// 1clk delay
module delay1_9bit (
   input [7:0] D8,
   input D1,
   input CLK,
   input RSTN,
   output reg [7:0] Q8,
   output reg Q1
   );
   
always @ (posedge CLK, negedge RSTN) begin
   if (~RSTN) begin
      Q8 <= 0;
      Q1 <= 0;
   end
   else begin
      Q8 <= D8;
      Q1 <= D1;
   end
end

endmodule