module pipeMAC (
   input CLK,                     
   input RSTN,
   input start,                   // mac start 신호 입력
   input en_mac,                  // N값에 따른 mac on 결정
   input pre_valid,               // 왼쪽 mac의 vaild 입력
   input [3:0] count,             // T값에 따른 count 결정
   input signed [7:0] opA, opB,   // weight, transpose 요소 입력
   input signed [15:0] pre_in,    // 왼쪽 mac의 연산 결과 받아옴
   
   output [7:0] tr_opA,           // 딜레이가 걸린 opA를 아래 mac에 전달
   output tr_start,               // 아래쪽 mac을 start할 신호 생성
   output tr_valid,               // 오른쪽 mac의 vaild 전달
   output signed [15:0] out       // 오른쪽 mac에 연산결과 전달
);

reg [3:0] creg;                // start시 count를 할당받아 연산횟수 차감 
reg [7:0] Areg;                // 아래 mac에 전달할 opA를 1clk동안 저장
reg [15:0] reg_out;            // enable시 나오는 연산결과 저장
reg valid;                     // 연산 vaild 저장
reg trans_start;               // 다음 mac의 start신호 저장
wire en = (creg != 0);         // creg가 0이 아니면 enable 활성화

// creg, trans_start 결정
always @(posedge CLK or negedge RSTN) begin
   if (~RSTN) begin
      creg <= 0;
      trans_start <= 0;
   end else if (start && en_mac) begin
      creg <= count;
      trans_start <= start;
   end else if (en) begin
      creg <= creg - 1;
      trans_start <= 0;
   end else begin
      creg <= creg;
      trans_start <= 0;
   end
end

// 출력할 결과값을 결정, 연산과정 포함
always @(posedge CLK or negedge RSTN) begin
   if (~RSTN) begin
      reg_out <= 0;
      valid <= 0;
      Areg <= 0;
   end else if (en) begin
      reg_out <= opA * opB + pre_in;
      valid <= 1;
      Areg <= opA;
   end else begin
      valid <= 0;
      reg_out <= pre_in;
   end
end
   
assign out = en_mac ? reg_out[15:0] : pre_in;     // N값에 따라 왼쪽 mac 결과만 전달만 할지 결정
assign tr_opA = Areg;                             
assign tr_valid = en_mac? valid : pre_valid;      // N값에 따라 vaild 전달값 결정
assign tr_start = trans_start;
   
endmodule