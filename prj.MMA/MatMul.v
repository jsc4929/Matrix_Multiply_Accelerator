module MatMul(
   input CLK,
   input RSTN,
   input [5*8-1:0] Weight_i,    // 5xN 행렬을 한 행씩 입력받음
   input [5*8-1:0] In_i,        // NxT 행렬을 한 열씩 입력받음
   input enW_i,                 // weight 입력 중
   input enI_i,                 // In_i 입력중
   input [2:0] mode_N,          // mac N열 활성화
   input [3:0] count,           // 각 unit이 가산할 횟수(T)

   output [5*8-1:0] OUT_o,      // 5xT 행렬의 한 열씩 출력
   output VAL_o,                // 유효한 OUT_o를 출력할 시 활성화
   output OV_o                  // overflow (16bit -> 8bit)
);

wire [7:0]  tr_Ini [24:0];      // mac간 In_i를 아래 mac으로 전달
wire [15:0] tr_acc [24:0];      // 가산한 값을 우측 mac에 전달

wire [4:0] check_ov;            // 마지막 tr_acc(결과)에 대한 overflow 확인결과
wire [4:0] delay_ov;            // 결과값에 맞춰서 overflow를 delay

wire [4:0]  delay_start_mac;    // start 입력 전, 딜레이시킨 start신호
wire [24:0] tr_valid;           // 이전 MAC값의 유효성을 우측 mac에 전달
wire [19:0] tr_start;           // mac 시작 신호를 아래 mac에 전달
wire [7:0] result [4:0];        // 출력할 값

reg  [7:0] opA_In [4:0];        // 각 열 mac에 In_i
reg [39:0] weight [4:0];        // 행마다 mac에 weight

reg [4:0] en_mac;               // N값에 따라 mac 활성화 결정
reg start_mac;                  // mac에 계산 시작을 알릴 start신호
reg oneclk_start;               // start신호를 1clk만 주기위함

//ctrl
always @ (*) begin
   case (mode_N)  // N열 mac활성화
      1 : en_mac = 5'b00001;
      2 : en_mac = 5'b00011;
      3 : en_mac = 5'b00111;
      4 : en_mac = 5'b01111;
      5 : en_mac = 5'b11111;
      default: en_mac = 5'b00000;
   endcase
end 

//mac에 weight할당 5행의 mac부터 윗 행으로 shift로 입력
always @ (posedge CLK, negedge RSTN) begin
   if (~RSTN)  begin
      weight[0] <= 40'b0;
      weight[1] <= 40'b0;
      weight[2] <= 40'b0;
      weight[3] <= 40'b0;
      weight[4] <= 40'b0;

   end else if (enW_i) begin    // enW_i일 때 weight 할당 
      weight[0] <= weight[1];
      weight[1] <= weight[2];
      weight[2] <= weight[3];
      weight[3] <= weight[4];
      weight[4] <= Weight_i;
   end
end 

//In_i 8bit씩 분배 + 동기화
always @ (posedge CLK, negedge RSTN) begin
   if (~RSTN) begin 
      opA_In[0] <= 0;
      opA_In[1] <= 0;
      opA_In[2] <= 0;
      opA_In[3] <= 0;
      opA_In[4] <= 0;

   end else if (enI_i) begin
      opA_In[0] <= In_i[39:32];
      opA_In[1] <= In_i[31:24];
      opA_In[2] <= In_i[23:16];
      opA_In[3] <= In_i[15:8];
      opA_In[4] <= In_i[7:0];
   end
end

// 1clk start 신호를 구현
always @ (posedge CLK, negedge RSTN) begin
   if(~RSTN) begin
      start_mac <= 0;
      oneclk_start <= 0;
   end else if (oneclk_start) begin
      start_mac <= 0;
   end else if (enI_i) begin
      start_mac <= 1;
      oneclk_start <= 1;
   end
end

// in_transpose 입력을 딜레이에 맞춰 단위 mac에 입력
delay1_9bit D1 (opA_In[0], start_mac, CLK, RSTN, tr_Ini[0], delay_start_mac[1]);
delay2_9bit D2 (opA_In[1], start_mac, CLK, RSTN, tr_Ini[5], delay_start_mac[2]);
delay3_9bit D3 (opA_In[2], start_mac, CLK, RSTN, tr_Ini[10], delay_start_mac[3]);
delay4_9bit D4 (opA_In[3], start_mac, CLK, RSTN, tr_Ini[15], delay_start_mac[4]);
delay5_9bit D5 (opA_In[4], 0, CLK, RSTN, tr_Ini[20],);
assign delay_start_mac[0] = start_mac;

// 5행 mac 출력의 하위 8비트만 잘라 딜레이에 맞춰 한번에 출력
delay4_9bit Dout1 (tr_acc[20][7:0], check_ov[0], CLK, RSTN, result[0], delay_ov[0]);
delay3_9bit Dout2 (tr_acc[21][7:0], check_ov[1], CLK, RSTN, result[1], delay_ov[1]);
delay2_9bit Dout3 (tr_acc[22][7:0], check_ov[2], CLK, RSTN, result[2], delay_ov[2]);
delay1_9bit Dout4 (tr_acc[23][7:0], check_ov[3], CLK, RSTN, result[3], delay_ov[3]);
assign result[4] = tr_acc[24][7:0];

// mac 16비트 연산 결과의 overflow 발생 확인
assign delay_ov[4] = check_ov[4];
ov_check check1 (tr_acc[20], check_ov[0]);
ov_check check2 (tr_acc[21], check_ov[1]);
ov_check check3 (tr_acc[22], check_ov[2]);
ov_check check4 (tr_acc[23], check_ov[3]);
ov_check check5 (tr_acc[24], check_ov[4]);


// 1열
pipeMAC u11( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[0]), .opB(weight[0][39:32]), .start(delay_start_mac[0]), .en_mac(en_mac[0]), .pre_valid(0), .count(count), .pre_in(0), .tr_opA(tr_Ini[1]), .tr_start(tr_start[0]), .tr_valid(tr_valid[0]), .out(tr_acc[0]));
pipeMAC u21( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[1]), .opB(weight[1][39:32]), .start(tr_start[0]), .en_mac(en_mac[0]), .pre_valid(0), .count(count), .pre_in(0), .tr_opA(tr_Ini[2]),  .tr_start(tr_start[1]), .tr_valid(tr_valid[1]), .out(tr_acc[1]));
pipeMAC u31( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[2]), .opB(weight[2][39:32]), .start(tr_start[1]), .en_mac(en_mac[0]), .pre_valid(0), .count(count), .pre_in(0), .tr_opA(tr_Ini[3]),  .tr_start(tr_start[2]), .tr_valid(tr_valid[2]), .out(tr_acc[2]));
pipeMAC u41( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[3]), .opB(weight[3][39:32]), .start(tr_start[2]), .en_mac(en_mac[0]), .pre_valid(0), .count(count), .pre_in(0), .tr_opA(tr_Ini[4]),  .tr_start(tr_start[3]), .tr_valid(tr_valid[3]), .out(tr_acc[3]));
pipeMAC u51( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[4]), .opB(weight[4][39:32]), .start(tr_start[3]), .en_mac(en_mac[0]), .pre_valid(0), .count(count), .pre_in(0), .tr_opA(),  .tr_start(), .tr_valid(tr_valid[4]), .out(tr_acc[4]));
// 2열
pipeMAC u12( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[5]), .opB(weight[0][31:24]), .start(delay_start_mac[1]), .en_mac(en_mac[1]), .pre_valid(tr_valid[0]), .count(count), .pre_in(tr_acc[0]), .tr_opA(tr_Ini[6]),  .tr_start(tr_start[4]), .tr_valid(tr_valid[5]), .out(tr_acc[5]));
pipeMAC u22( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[6]), .opB(weight[1][31:24]), .start(tr_start[4]), .en_mac(en_mac[1]), .pre_valid(tr_valid[1]), .count(count), .pre_in(tr_acc[1]), .tr_opA(tr_Ini[7]),  .tr_start(tr_start[5]), .tr_valid(tr_valid[6]), .out(tr_acc[6]));
pipeMAC u32( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[7]), .opB(weight[2][31:24]), .start(tr_start[5]), .en_mac(en_mac[1]), .pre_valid(tr_valid[2]), .count(count), .pre_in(tr_acc[2]), .tr_opA(tr_Ini[8]),  .tr_start(tr_start[6]), .tr_valid(tr_valid[7]), .out(tr_acc[7]));
pipeMAC u42( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[8]), .opB(weight[3][31:24]), .start(tr_start[6]), .en_mac(en_mac[1]), .pre_valid(tr_valid[3]), .count(count), .pre_in(tr_acc[3]), .tr_opA(tr_Ini[9]),  .tr_start(tr_start[7]), .tr_valid(tr_valid[8]), .out(tr_acc[8]));
pipeMAC u52( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[9]), .opB(weight[4][31:24]), .start(tr_start[7]), .en_mac(en_mac[1]), .pre_valid(tr_valid[4]), .count(count), .pre_in(tr_acc[4]), .tr_opA(),  .tr_start(), .tr_valid(tr_valid[9]), .out(tr_acc[9]));
// 3열
pipeMAC u13( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[10]), .opB(weight[0][23:16]), .start(delay_start_mac[2]), .en_mac(en_mac[2]), .pre_valid(tr_valid[5]), .count(count), .pre_in(tr_acc[5]), .tr_opA(tr_Ini[11]),  .tr_start(tr_start[8]), .tr_valid(tr_valid[10]),.out(tr_acc[10]));
pipeMAC u23( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[11]), .opB(weight[1][23:16]), .start(tr_start[8]), .en_mac(en_mac[2]), .pre_valid(tr_valid[6]), .count(count), .pre_in(tr_acc[6]), .tr_opA(tr_Ini[12]),  .tr_start(tr_start[9]), .tr_valid(tr_valid[11]), .out(tr_acc[11]));
pipeMAC u33( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[12]), .opB(weight[2][23:16]), .start(tr_start[9]), .en_mac(en_mac[2]), .pre_valid(tr_valid[7]), .count(count), .pre_in(tr_acc[7]), .tr_opA(tr_Ini[13]),  .tr_start(tr_start[10]), .tr_valid(tr_valid[12]), .out(tr_acc[12]));
pipeMAC u43( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[13]), .opB(weight[3][23:16]), .start(tr_start[10]), .en_mac(en_mac[2]), .pre_valid(tr_valid[8]), .count(count), .pre_in(tr_acc[8]), .tr_opA(tr_Ini[14]),  .tr_start(tr_start[11]), .tr_valid(tr_valid[13]), .out(tr_acc[13]));
pipeMAC u53( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[14]), .opB(weight[4][23:16]), .start(tr_start[11]), .en_mac(en_mac[2]), .pre_valid(tr_valid[9]), .count(count), .pre_in(tr_acc[9]), .tr_opA(),  .tr_start(), .tr_valid(tr_valid[14]), .out(tr_acc[14]));
// 4열
pipeMAC u14( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[15]), .opB(weight[0][15:8]), .start(delay_start_mac[3]), .en_mac(en_mac[3]), .pre_valid(tr_valid[10]), .count(count), .pre_in(tr_acc[10]), .tr_opA(tr_Ini[16]),  .tr_start(tr_start[12]), .tr_valid(tr_valid[15]), .out(tr_acc[15]));
pipeMAC u24( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[16]), .opB(weight[1][15:8]), .start(tr_start[12]), .en_mac(en_mac[3]), .pre_valid(tr_valid[11]), .count(count), .pre_in(tr_acc[11]), .tr_opA(tr_Ini[17]),  .tr_start(tr_start[13]), .tr_valid(tr_valid[16]), .out(tr_acc[16]));
pipeMAC u34( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[17]), .opB(weight[2][15:8]), .start(tr_start[13]), .en_mac(en_mac[3]), .pre_valid(tr_valid[12]), .count(count), .pre_in(tr_acc[12]), .tr_opA(tr_Ini[18]),  .tr_start(tr_start[14]), .tr_valid(tr_valid[17]), .out(tr_acc[17]));
pipeMAC u44( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[18]), .opB(weight[3][15:8]), .start(tr_start[14]), .en_mac(en_mac[3]), .pre_valid(tr_valid[13]), .count(count), .pre_in(tr_acc[13]), .tr_opA(tr_Ini[19]),  .tr_start(tr_start[15]), .tr_valid(tr_valid[18]), .out(tr_acc[18]));
pipeMAC u54( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[19]), .opB(weight[4][15:8]), .start(tr_start[15]), .en_mac(en_mac[3]), .pre_valid(tr_valid[14]), .count(count), .pre_in(tr_acc[14]), .tr_opA(),  .tr_start(), .tr_valid(tr_valid[19]), .out(tr_acc[19]));
// 5열
pipeMAC u15( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[20]), .opB(weight[0][7:0]), .start(delay_start_mac[4]), .en_mac(en_mac[4]), .pre_valid(tr_valid[15]), .count(count), .pre_in(tr_acc[15]), .tr_opA(tr_Ini[21]),  .tr_start(tr_start[16]), .tr_valid(tr_valid[20]), .out(tr_acc[20]));
pipeMAC u25( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[21]), .opB(weight[1][7:0]), .start(tr_start[16]), .en_mac(en_mac[4]), .pre_valid(tr_valid[16]), .count(count), .pre_in(tr_acc[16]), .tr_opA(tr_Ini[22]),  .tr_start(tr_start[17]), .tr_valid(tr_valid[21]), .out(tr_acc[21]));
pipeMAC u35( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[22]), .opB(weight[2][7:0]), .start(tr_start[17]), .en_mac(en_mac[4]), .pre_valid(tr_valid[17]), .count(count), .pre_in(tr_acc[17]), .tr_opA(tr_Ini[23]),  .tr_start(tr_start[18]), .tr_valid(tr_valid[22]), .out(tr_acc[22]));
pipeMAC u45( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[23]), .opB(weight[3][7:0]), .start(tr_start[18]), .en_mac(en_mac[4]), .pre_valid(tr_valid[18]), .count(count), .pre_in(tr_acc[18]), .tr_opA(tr_Ini[24]),  .tr_start(tr_start[19]), .tr_valid(tr_valid[23]), .out(tr_acc[23]));
pipeMAC u55( .CLK(CLK), .RSTN(RSTN), .opA(tr_Ini[24]), .opB(weight[4][7:0]), .start(tr_start[19]), .en_mac(en_mac[4]), .pre_valid(tr_valid[19]), .count(count), .pre_in(tr_acc[19]), .tr_opA(), .tr_start(), .tr_valid(tr_valid[24]), .out(tr_acc[24]));

// OUT_o
assign OUT_o = {result[0], result[1], result[2], result[3], result[4]};   // 딜레이에 맞춰 각 열의 출력이 한번에 생성

// OV_o
assign OV_o = delay_ov != 0;      // 출력되는 각 열에서 overflow가 하나라도 발생시 OV_o 생성

// VAL_o
assign VAL_o = tr_valid[24];      // u55 mac의 값이 유효하면 VAL_o 유효

endmodule

