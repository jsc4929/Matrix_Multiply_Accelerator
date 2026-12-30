// 16비트 mac 결과의 overflow 확인 모듈
module ov_check (
   input signed [15:0] mac_out,
   output ov
   );
   
   assign ov = (mac_out > 127 || mac_out < -128);
endmodule