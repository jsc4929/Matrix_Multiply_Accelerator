// 4clk delay
module delay4_9bit (
   input [7:0] D8,
   input D1,
   input CLK,
   input RSTN,
   output reg [7:0] Q8,
   output reg Q1
   );

   reg [26:0] data;
   
always @ (posedge CLK, negedge RSTN) begin
   if (~RSTN) begin
      Q8 <= 0;
      Q1 <= 0;
      data <= 0;
   end else begin
      data[8:0] <= {D1,D8};
      data[17:9] <= data[8:0];
      data[26:18] <= data[17:9];
      Q8 <= data[25:18];
      Q1 <= data[26];
   end
end
endmodule
