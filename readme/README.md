# Matrix Multiplier Accelerator – Systolic Array

## 1. Project Overview

**Systolic Array 기반 Matrix Multiplication Accelerator 설계**

다수의 MAC(Multiply-Accumulate) 연산 유닛을 규칙적으로 배열한 Systolic Array 구조를 활용하여 행렬 곱셈을 수행하는 하드웨어 가속기를 설계했습니다.

각 MAC이 독립적으로 곱셈 및 누산 연산을 수행하고, 입력 데이터와 연산 결과를 다음 MAC으로 전달하도록 구성했습니다. 또한 입력 행렬의 크기에 따라 활성화되는 MAC 열을 제어하여 다양한 행렬 크기에 대응할 수 있도록 구현했습니다.

- **Development Language:** Verilog HDL
- **Simulation:** Icarus Verilog
- **Waveform Analysis:** GTKWave
- **Architecture:** 5×5 Systolic Array
- **Project Type:** 2인 학부 팀 프로젝트
- **Role:** 역할을 나누지 않고 공동 작업
## 2. Design Specification

| 항목 | 내용 |
|---|---|
| Architecture | 5×5 Systolic Array |
| Processing Element | MAC (Multiply-Accumulate) |
| Weight Matrix | 5×N |
| Input Matrix | N×T |
| Output Matrix | 5×T |
| Supported N | 1~5 |
| Supported T | 1~10 |
| Operand A / B | Signed 8-bit |
| Multiplication Result | 16-bit |
| Accumulator | Signed 16-bit |
| MAC Output | Signed 16-bit |
| Final Output | 8-bit × 5 (40-bit bus) |
| Overflow Detection | Signed 8-bit 범위 검사 |

행렬 연산은 다음과 같이 구성됩니다.

```math
(5 \times N) \times (N \times T) = (5 \times T)
```

![MatMul block diagram](images/block_diagram.png)

고정된 5×5 MAC 구조에서 `mode_N`을 이용해 연산에 필요한 MAC 열을 활성화합니다. 이를 통해 N의 크기가 달라져도 동일한 Systolic Array 구조를 활용할 수 있도록 설계했습니다.

## 3. Architecture

### 3.1 Systolic Array

Systolic Array는 다수의 Processing Element가 규칙적으로 배열되어 데이터를 전달하면서 병렬 연산을 수행하는 구조입니다.

본 프로젝트에서는 `pipeMAC` 모듈을 5×5 형태로 배열했습니다.

- **Parallel Processing:** 여러 MAC이 독립적으로 연산 수행
- **Data Propagation:** `tr_Ini`, `tr_acc` 신호를 통한 데이터 및 연산 결과 전달
- **Scalability:** `mode_N`을 이용한 MAC 열 선택적 활성화

각 MAC은 입력 데이터와 이전 MAC의 연산 결과를 전달받아 연산합니다. 활성화되지 않은 MAC은 연산을 수행하지 않고 이전 MAC의 결과를 다음 단계로 전달하도록 구성했습니다.

![MAC index](images/mac_index.png)

*MAC 배치와 port/wire index 순서*

### 3.2 Control Unit

Control Unit은 Weight 및 Input 데이터의 로드와 MAC의 연산 시작 시점을 제어합니다.

주요 제어 신호:

| Signal | Description |
|---|---|
| `enW_i` | Weight 입력 활성화 |
| `enI_i` | Input 데이터 입력 활성화 |
| `mode_N` | 활성화할 MAC 열 선택 |
| `count` | MAC 연산 횟수 제어 |
| `start_mac` | MAC 연산 시작 신호 |

![Control unit](images/control_unit.png)

**동작 순서**

1. `enW_i`가 활성화되면 Weight 데이터를 입력합니다.
2. Weight 입력이 완료되면 `enW_i`를 비활성화합니다.
3. 이후 `enI_i`를 활성화하여 Input 데이터를 입력합니다.
4. `enI_i`의 시작에 맞춰 `start_mac`을 생성하고 MAC 연산을 시작합니다.

`mode_N`에 따라 필요한 MAC 열만 연산에 참여하도록 제어하며, 비활성화된 MAC은 이전 MAC의 결과를 전달합니다.

![MAC enable (N = 3)](images/mac_enable.png)

*`N = 3`일 때의 MAC 열 활성화*

### 3.3 Data Path

![MatMul datapath](images/datapath.png)

Data Path에서는 입력 데이터의 전달 순서와 MAC 연산 시점을 정렬합니다.

입력 데이터 `In_i[39:0]`는 8-bit 단위의 5개 데이터로 분할되어 MAC 구조에 전달됩니다.

입력은 열별로, 출력은 행별로 올바른 타이밍의 데이터와 연산 시작 신호를 전달받도록 `delay1`~`delay5` 모듈을 사용했습니다.

**Start 신호와 Input 데이터의 타이밍 정렬**

![Input delay](images/input_delay.png)

*빨강: `start_mac`, 파랑: `opA_In`*

`start_mac`은 `opA_In`보다 먼저 MAC에 전달되도록 구성했습니다.

이는 MAC이 연산 시작 신호를 먼저 인식한 후 첫 번째 입력 데이터를 올바르게 처리하도록 하기 위한 것입니다.

Delay 회로는 다음과 같이 구성했습니다.

- 1클럭 지연: Flip-Flop
- 2클럭 이상 지연: Shift Register

이를 통해 열별 입력 데이터와 연산 시작 신호의 전달 시점을 조정하고, MAC 간 데이터 처리 타이밍을 정렬했습니다.

## 4. MAC Unit

### 4.1 MAC Interface

각 `pipeMAC`은 다음과 같은 주요 신호를 사용합니다.

| Signal | Description |
|---|---|
| `opA` | Signed 8-bit 입력 데이터 |
| `opB` | Signed 8-bit Weight 데이터 |
| `start` | 연산 시작 신호 |
| `en_mac` | MAC 활성화 여부 |
| `count` | 연산 횟수 제어 |
| `pre_valid` | 이전 MAC 결과의 유효성 |
| `pre_in` | 이전 MAC에서 전달된 16-bit 연산 결과 |
| `tr_opA` | 다음 MAC으로 전달할 입력 데이터 |
| `tr_start` | 다음 MAC으로 전달할 시작 신호 |
| `tr_valid` | 연산 결과의 유효성 |
| `out` | Signed 16-bit MAC 연산 결과 |

첫 번째 MAC 열은 이전 MAC으로부터 전달받는 입력이 없으므로 이전 결과와 valid 입력을 초기화합니다.

이후 MAC들은 이전 MAC의 연산 결과와 valid 신호를 전달받아 연산에 활용합니다.

![pipeMAC interface](images/mac_interface.png)

### 4.2 MAC Operation

각 MAC은 입력 Operand A와 Operand B를 곱하고, 이전 누산 결과를 더하는 Multiply-Accumulate 연산을 수행합니다.

```math
ACC_{next} = A \times B + ACC_{previous}
```

- Operand A: Signed 8-bit
- Operand B: Signed 8-bit
- Multiplication Result: 16-bit
- Accumulator: Signed 16-bit
- MAC Output: Signed 16-bit

MAC의 활성화 여부에 따라 출력 동작을 구분합니다.

- **활성 MAC:** Multiply-Accumulate 연산을 수행하고 결과와 valid 신호를 출력
- **비활성 MAC:** 연산을 수행하지 않고 이전 MAC의 결과를 valid 신호를 다음 단계로 전달

이를 통해 활성화된 MAC 열에서 연산을 수행하면서 전체 데이터 전달 구조를 유지합니다.

## 5. Output & Overflow Detection

Systolic Array에서 생성된 연산 결과는 `tr_acc`를 통해 출력 단계로 전달됩니다.

각 MAC의 누산 결과는 Signed 16-bit이며, 최종 행렬 출력은 각 행의 결과를 8-bit로 변환하여 구성합니다.

### 5.1 Output Data

최종 출력 버스 `OUT_o`는 5개의 8-bit 결과를 연결한 40-bit 버스입니다.

```verilog
OUT_o = {result[0], result[1], result[2], result[3], result[4]};
```

각 MAC의 16-bit 결과 중 하위 8-bit를 최종 출력으로 사용합니다.

### 5.2 Overflow Detection

Signed 8-bit의 표현 범위는 다음과 같습니다.

```math
-128 \leq Result \leq 127
```

`ov_check` 모듈은 최종 16-bit 연산 결과가 해당 범위를 벗어나는지 검사합니다.

- 최종 결과가 -128~127 범위 안에 있으면 Overflow가 발생하지 않습니다.
- 최종 결과가 범위를 벗어나면 Overflow 플래그를 활성화합니다.
- Overflow 발생 여부와 관계없이 출력 데이터는 하위 8-bit를 전달합니다.

따라서 본 설계는 출력값을 127 또는 -128로 제한하는 Saturation 방식이 아니라, **하위 8-bit 추출과 Overflow 플래그 검출 방식**을 사용합니다.

### 5.3 Output Signals

| Signal | Description |
|---|---|
| `OUT_o` | 최종 8-bit 결과 5개를 연결한 40-bit 출력 버스 |
| `OV_o` | 출력되는 한 열에서 Overflow 발생 여부 |
| `VAL_o` | 5행의 결과가 모두 출력되었음을 나타내는 valid 신호 |

- `OUT_o`: Delay를 통해 한 클럭에 한 열의 결과를 출력합니다.
- `OV_o`: 출력되는 한 열의 결과 중 하나라도 Overflow가 발생하면 활성화됩니다.
- `VAL_o`: 5행 결과의 valid가 출력되어 한 열의 결과가 모두 출력되었음을 나타냅니다.

## 6. Verification

제공받은 Testbench를 활용하여 행렬 크기별 연산 결과를 검증했습니다.

**Verification Scope**

| Parameter | Test Range |
|---|---|
| N | 1~5 |
| T | 1~10 |
| Total Combinations | 50 |

지원하는 모든 N, T 조합에서 시뮬레이션을 수행하고 각 조건에 대한 출력 결과를 확인했습니다.

검증 과정에서는 다음 항목을 중점적으로 확인했습니다.

- Weight 및 Input 데이터 로드 순서
- `mode_N`에 따른 MAC 활성화 제어
- MAC 간 데이터 및 연산 결과 전달
- `start_mac`과 `opA_In`의 입력 타이밍
- 최종 출력 데이터와 valid 신호의 타이밍
- 최종 결과의 Overflow 검출

Icarus Verilog 시뮬레이션 결과를 확인하고 GTKWave를 이용해 주요 신호의 동작 및 출력 타이밍을 분석했습니다.

### Simulation Result (N = 5, T = 10)

![Simulation log](images/sim_log.png)

![Waveform](images/waveform.png)

## 7. Project Contribution

2인 팀 프로젝트로 진행했으며, 행렬 곱셈 가속기의 RTL 설계와 검증 과정을 팀원과 협업하여 수행했습니다.

**주요 설계 및 구현 내용**

- Systolic Array 기반 5×5 MAC 구조 설계
- `mode_N`을 이용한 MAC 활성화 제어
- Weight 및 Input 데이터 전달 제어
- MAC 간 연산 결과와 valid 신호 전달 구조 구현
- Delay 모듈을 이용한 입력 및 출력 타이밍 정렬
- 최종 출력 데이터의 Overflow 검출
- 제공된 Testbench를 활용한 시뮬레이션 및 결과 검증

## 8. Project Structure

```text
Matrix_Multiplier_Accelerator/
├── MatMul.v
├── pipeMAC.v
├── ov_check.v
├── delay1.v
├── delay2.v
├── delay3.v
├── delay4.v
├── delay5.v
├── testbench.v
├── weight.hex
├── in_transpose.hex
└── prj1.f
```

| File | Description |
|---|---|
| `MatMul.v` | 전체 Matrix Multiplier 및 Control/Data Path 구성 |
| `pipeMAC.v` | 곱셈 및 누산 연산을 수행하는 MAC 모듈 |
| `ov_check.v` | 최종 출력 데이터의 Overflow 검사 |
| `delay1.v`~`delay5.v` | 입력 및 출력 타이밍 정렬 |
| `testbench.v` | 제공 받은 Testbench |
| `weight.hex` | Weight 행렬의 시뮬레이션 입력 데이터 |
| `in_transpose.hex` | 전치된 Input 행렬의 시뮬레이션 입력 데이터 |
| `prj1.f` | 시뮬레이션 파일 목록 |

## 9. Notes

과제 명세에 따라 다음 조건으로 설계했습니다.

- **Overflow 검출**: MAC 내부 연산 중의 overflow는 고려하지 않고, 마지막 연산 결과에만 적용
- **1회 연산**: 연속 연산을 위한 재시작 기능 없이, 행렬 곱셈을 1회만 수행
