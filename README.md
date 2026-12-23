# Trunky – Isaac Sim 기반 자율 쓰레기 수거 로봇

## 1. Introduction

공원 내 쓰레기를 탐지하고 수거하여 종류별로 분류하는 자율 환경 미화 로봇입니다. NVIDIA Isaac Sim에서 AMR과 협동로봇을 하나의 이동형 매니퓰레이터로 구성하고, ROS 2를 통해 자율주행·비전·로봇팔 제어를 연동하였습니다.

AMR은 지정된 순찰 경로를 따라 이동하며 쓰레기를 발견하면 정렬 및 접근합니다. 매니퓰레이터는 손목 카메라를 통해 물체의 3차원 위치와 파지 자세를 계산하고, 캔과 플라스틱병을 수거하여 분리수거함에 투입합니다.

- **개발 기간:** 2026.07.31 ~ 2026.08.12 (13일)
- **개발 인원:** 5명
- **개발 환경:** NVIDIA Isaac Sim 5.1.0, ROS 2 Humble
- **담당 분야:** 매니퓰레이터 제어, 파지 자세 생성 및 좌표계 정합
- **발표 자료:** [최종 발표 PDF](docs/final_presentation.pdf)

<p align="center">
  <img src="assets/images/robot_system.png" width="760" alt="Trunky 로봇 구성"/>
</p>

---

## 2. System Architecture

<p align="center">
  <img src="assets/images/system_architecture.png" width="950" alt="시스템 아키텍처"/>
</p>

통합 실행 PC에서 Isaac Sim과 매니퓰레이터 PnP 제어, Nav2 및 순찰 제어 노드를 실행하고, 별도의 비전 PC에서 YOLO 추론을 수행합니다. ROS 2 DDS를 통해 두 PC의 RGB-D 영상, 점군 및 제어 신호를 교환합니다.

| Module | Description |
| --- | --- |
| Isaac Sim | 공원 환경, AMR, M0609, 그리퍼 및 센서 시뮬레이션 |
| AMR Navigation | Nav2 기반 경유지 순찰, 장애물 회피, 쓰레기 정렬 및 접근 |
| AI Vision | YOLOv8n-seg 기반 쓰레기 탐지, 거리 추정, 클래스별 3D 점군 발행 |
| Manipulator | 점군 기반 파지 자세 생성, RMPflow 제어, 적응형 그리퍼 제어 |
| Task Control | AMR 접근 완료 및 로봇팔 작업 완료 신호를 통한 작업 연동 |

※ 아키텍처 그림은 외부 비전 소스가 분리되어 있던 배포 구성을 기준으로 작성했습니다. 현재 저장소에는 외부 비전 노드의 소스 코드도 포함합니다.

### Operation Flow

<p align="center">
  <img src="assets/images/operation_flowchart.png" width="950" alt="순찰 및 쓰레기 수거 플로우차트"/>
</p>

---

## 3. Key Features

- Isaac Sim 기반 공원 환경 및 이동형 매니퓰레이터 구축
- Nav2를 활용한 웨이포인트 순찰 및 장애물 회피
- YOLO Segmentation과 RGB-D 기반 쓰레기 탐지 및 3차원 점군 생성
- PCA 기반 물체 중심 및 6D 파지 자세 생성
- 손목 카메라를 활용한 연속 탐색 및 근거리 재관측
- RMPflow 기반 Cartesian 자세 제어 및 클래스별 분리수거
- AMR과 매니퓰레이터 사이의 작업 상태 연동 및 Home 복귀

---

## 4. System Details

### 4.1 Simulation Environment

Isaac Sim 내에 산책로, 벤치, 광장, 보행자 및 쓰레기가 포함된 공원 환경을 구성하였습니다. Nova Carter 기반 AMR에 Doosan M0609, RG2-FT 그리퍼, RGB-D 카메라 및 2분할 수거함을 탑재하였습니다.

전·후방 LiDAR는 자율주행에 사용하며, 전방 RGB-D 카메라는 수거 지점 접근, 손목 RGB-D 카메라는 정밀 파지에 사용합니다.

<p align="center">
  <img src="assets/images/park_environment.png" width="800" alt="공원 환경과 두 수거 지점의 순찰 경로"/>
</p>

통합 시연에서는 S자 산책로 옆 벤치와 북측 광장 테이블을 수거 지점으로 설정하였습니다. 두 지점의 작업을 마친 뒤 경유지를 역순으로 이동하여 Home으로 복귀합니다.

### 4.2 AMR Navigation

Nav2의 Planner 및 DWB Controller를 활용하여 지정 경유지 사이의 주행을 구현하였습니다. 전·후방 LiDAR의 자기 몸체 검출을 제거하고, Costmap과 Keepout Mask를 적용하여 주행 가능 영역을 구성하였습니다.

- **Waypoint Patrol:** 사전에 정의한 경유지를 순서대로 이동
- **Alignment:** 쓰레기 bbox 중심과 영상 중앙의 오차를 이용해 방향 정렬
- **Approach:** RGB-D 거리 정보에 따라 접근 (통합 시나리오 1차 0.30 m, 2차 0.27 m)
- **Task Handover:** 정렬 완료 신호를 발행하고 로봇팔 작업 완료 대기
- **BackUp & Return:** 접근한 거리를 기준으로 후진한 뒤 다음 지점 이동 및 Home 복귀

### 4.3 Environment Perception

YOLOv8n-seg를 사용하여 시뮬레이션 환경에서 캔, 종이, 플라스틱, 일반 쓰레기를 분류하였습니다. 전방 카메라와 손목 카메라의 역할을 분리하여 AMR에는 정렬용 bbox·거리 정보를, 매니퓰레이터에는 클래스별 점군을 전달합니다.

<p align="center">
  <img src="assets/images/segmentation_pointcloud.png" width="760" alt="Segmentation mask와 Depth를 이용한 점군 생성 과정"/>
</p>

- 동일한 timestamp의 RGB·Depth 영상을 사용하여 두 영상의 정합 유지
- Segmentation mask 내부의 유효 깊이값을 추출하고 배경 및 지지 평면 제거
- 카메라 내부 파라미터를 이용하여 깊이값을 3D 좌표로 역투영
- TF를 통해 카메라 좌표계의 점군을 map 좌표계로 변환
- 통합 수거 동작에서는 클래스 0(캔), 클래스 2(플라스틱)의 점군을 사용

#### Model Performance

| Metric | Result |
| --- | ---: |
| 초기 YOLOv8n-seg Mask mAP50-95 | 86.48% |
| Fine-tuned Mask mAP50-95 | 89.44% |
| Fine-tuned Mask mAP50 | 97.96% |
| Mask mAP50-95 개선 | +2.96%p |

<p align="center">
  <img src="assets/images/segmentation_performance.png" width="700" alt="파인튜닝 학습 지표"/>
</p>

위 결과는 시뮬레이션 데이터 기준이며, 실제 카메라 환경의 검출 정확도, 거리·3D 좌표 오차 및 통신 지연에 대해서는 추가 정량 검증이 필요합니다.

### 4.4 Grasp Pose Estimation

고정된 파지 자세를 적용하는 대신 손목 카메라로부터 수신한 물체 점군을 분석하여 위치와 방향을 계산하였습니다.

<p align="center">
  <img src="assets/images/pointcloud_tf.jpg" width="720" alt="RViz 및 ROS 2 점군 좌표 변환 확인"/>
</p>

#### PointCloud & PCA

1. map 좌표계의 유효 점군을 수신하고 이상치의 영향을 줄이기 위해 percentile 기반 경계를 계산합니다.
2. XY 평면에서 공분산 행렬의 고유벡터를 사용하여 물체의 장축과 단축을 추정합니다.
3. PCA 축별 경계의 중점을 이용하여 파지 중심을 보정하고, 단축 방향의 물체 폭을 계산합니다.
4. 수직 접근 방향과 그리퍼 개폐축을 각각 World -Z, 물체의 단축 방향에 맞추어 목표 위치 및 Quaternion 자세를 생성합니다.

장축과 단축이 명확히 구분되지 않는 점군은 고유값 비율을 검사하여 방향 추정의 신뢰성을 확인합니다.

<p align="center">
  <img src="assets/images/tcp_alignment.jpg" width="650" alt="RViz에서 TCP 좌표축 확인"/>
</p>

#### Active Perception

원거리 관측만으로는 물체 점군이 부족하거나 방향 추정이 불안정할 수 있습니다. 이를 보완하기 위해 Joint 6 연속 회전 중 유효 점군을 탐색하고, 탐지 시 회전을 멈추어 접근한 후 근거리에서 물체를 다시 관측하도록 구성하였습니다.

| Joint 6 탐색 | 근거리 재관측 |
| :---: | :---: |
| <img src="assets/images/joint6_search.png" width="400" alt="Joint 6 탐색 상태"/> | <img src="assets/images/active_perception.png" width="400" alt="근거리 재관측 상태"/> |

### 4.5 Manipulator Control & Task Execution

Isaac Sim의 RMPflow를 활용하여 목표 TCP 위치 및 자세에 대한 로봇팔 관절 명령을 생성하였습니다. AMR의 이동에 따라 로봇팔 베이스의 월드 좌표가 바뀌므로 매 제어 과정에서 RMPflow의 베이스 위치와 회전을 갱신합니다.

<p align="center">
  <img src="assets/demo/manipulator_grasp.gif" width="650" alt="RMPflow 기반 로봇팔 파지 동작"/>
</p>

#### Cartesian Control

- 목표 위치와 자세를 입력하고 실제 TCP의 도달 위치 및 축 방향 오차 확인
- Pre-grasp 단계에서 설정된 위치·방향 허용 오차에 도달한 뒤 다음 동작 진행
- 물체 크기에 맞춰 그리퍼 개방량을 조절하고, 단계적으로 하강하여 파지

#### Gripper Control & Recovery

<p align="center">
  <img src="assets/images/gripper_alignment.png" width="400" alt="손가락 중점 기반 접근 보정"/>
  <img src="assets/images/reverse_trajectory.png" width="400" alt="역궤적 복귀 기준 자세"/>
</p>

실제 양쪽 손가락의 위치로부터 중점을 구하여 목표 파지 중심과의 XY 오차를 보정하였습니다. 점군 단축의 폭에 따라 그리퍼 개방 및 닫힘 각도를 결정하며, 접근 중 기록한 관절 궤적을 역순으로 재생하여 기록한 경로를 따라 이전 자세로 복귀하도록 구성하였습니다.

수거한 물체는 클래스에 따라 지정된 분리수거함에 투입하며, 다음 물체 탐색 또는 AMR 작업 완료 신호로 이어집니다.

### 4.6 Troubleshooting

#### 1) AMR 회전 시 Costmap 왜곡

| Before | After |
| :---: | :---: |
| <img src="assets/images/costmap_issue.png" width="420" alt="회전 중 Costmap 왜곡 원인"/> | <img src="assets/images/costmap_resolution.png" width="420" alt="TF 체인 정합 및 확인"/> |

- **문제:** AMR이 회전할 때 LiDAR가 감지한 장애물이 로봇과 함께 움직이는 것처럼 Costmap이 왜곡되었습니다.
- **원인:** 좌표 변환 과정에서 TF가 여러 위치에서 중복 발행되어 기준 좌표계가 일치하지 않았습니다.
- **해결:** AMR과 LiDAR의 TF 연결을 정리하고 map → odom의 발행자를 하나로 제한하였습니다. 제자리 회전 및 TF 확인을 통해 고정 장애물의 map 좌표가 유지되는지 검증하였습니다.

#### 2) 이동형 로봇팔의 기준 좌표계 불일치

<p align="center">
  <img src="assets/demo/tf_validation.gif" width="650" alt="매니퓰레이터 TF 및 카메라 좌표축 검증"/>
</p>

- **문제:** AMR의 위치와 방향이 변한 뒤에도 기존 로봇팔 기준으로 목표를 전달하면 실제 수거 위치와 파지 목표가 어긋났습니다.
- **해결:** 카메라 Optical Frame부터 map까지의 TF 체인을 연결하고, Isaac Sim에서 움직이는 로봇팔 base_link의 월드 자세를 RMPflow에 갱신하였습니다. RViz와 Isaac Sim의 좌표축 및 점군 위치를 함께 확인하였습니다.

#### 3) 파지 목표와 실제 그리퍼의 위치 차이

- **문제:** 점군 중심 및 TCP 목표 위치에 도달하더라도 실제 그리퍼 손가락이 물체 중심과 일치하지 않거나 물체 방향과 개폐축이 어긋나는 문제가 발생하였습니다.
- **해결:** TCP 접근축과 개폐축을 검증하고 PCA 단축에 개폐축을 정렬하였습니다. 양쪽 손가락의 중점을 기준으로 접근 위치를 보정하고, 근거리 재관측과 단계 하강을 적용하였습니다.

#### 4) AMR 정렬 및 접근 지연

- bbox 오차 처리 주기를 5 Hz로 조정하여 반복 정렬 과정의 병목을 줄였습니다.
- 정렬·접근 구간의 비교 측정에서 180.66초에서 84.98초로 약 53% 단축하였습니다.

### 4.7 ROS 2 Communication

| Topic | Message Type | Description |
| --- | --- | --- |
| `/front_stereo_camera/amr/rgb`, `/front_stereo_camera/amr/depth` | Image | AMR 전방 RGB-D |
| `/robot_arm/rgb`, `/robot_arm/depth` | Image | 손목 RGB-D |
| `/amr/trash_target` | String | bbox·거리 JSON |
| `/robot_arm/trash_points/class_0` | PointCloud2 | 캔 점군 |
| `/robot_arm/trash_points/class_2` | PointCloud2 | 플라스틱 점군 |
| `/amr/arm_alignment_complete` | Bool | AMR 정렬·접근 완료 |
| `/robot_arm/task_complete` | Bool | 로봇팔 작업 완료 |
| `/cmd_vel_nav`, `/cmd_vel` | Twist | 주행 명령 및 속도 평활화 결과 |
| `/tf`, `/tf_static` | TFMessage | AMR·로봇팔·센서 좌표계 |
| `/clock` | Clock | 시뮬레이션 시간 |

작업 신호의 순서를 관리하여 AMR의 정렬·접근이 끝난 뒤 매니퓰레이터가 동작하고, 수거가 완료된 뒤 AMR이 다음 이동을 수행하도록 연동하였습니다.

---

## 5. Demo

### Integrated System

<p align="center">
  <img src="assets/images/integrated_result.png" width="850" alt="두 지점 수거 및 Home 복귀 성공"/>
</p>

최종 통합 시뮬레이션에서 첫 번째 지점의 페트병과 두 번째 지점의 병·캔, 총 3개 물체를 수거한 뒤 Home으로 복귀하는 시나리오를 수행하였습니다.

- [전체 시연 영상 (MP4)](assets/demo/final_demo.mp4)
- [최종 발표 자료](docs/final_presentation.pdf)

### Limitations

현재 시스템의 동적 장애물 회피는 주로 AMR 주행 과정에 적용되며, 매니퓰레이터 작업 중 사람과의 충돌 대응까지 확장하지는 못했습니다. 또한 수거 대상과 경유지가 정해진 시뮬레이션을 검증하였으며, 다양한 환경에서의 반복 수거 성공률과 실제 로봇 동작은 추가 검증이 필요합니다.

---

## 6. Technical Specifications

| Category | Specification |
| --- | --- |
| OS | Ubuntu 22.04.5 LTS |
| Simulator | NVIDIA Isaac Sim 5.1.0 |
| Middleware | ROS 2 Humble, Fast DDS |
| Language | Python 3.10 (ROS 2), Python 3.11 (Isaac Sim) |
| AMR | Nova Carter 기반 AMR |
| Manipulator | Doosan M0609 (6-DoF) |
| Gripper | OnRobot RG2-FT |
| Camera | Intel RealSense D455 × 2 |
| LiDAR | RPLIDAR S2E × 2 |
| Navigation | Nav2, DWB Controller, RViz2 |
| AI Vision | YOLOv8n-seg, PyTorch, OpenCV, NumPy |
| Manipulation | RMPflow, PCA, ROS 2 TF |
| Communication | ROS_DOMAIN_ID=108, rmw_fastrtps_cpp |
| Test GPU | NVIDIA GeForce RTX 5080 Laptop GPU |

※ 로봇과 센서의 사양은 시뮬레이션에 구성한 모델 기준입니다.

---

## 7. Project Structure

```text
isaac-sim-cleanrobot/
├── README.md
├── .gitignore
├── assets/
│   ├── demo/                    # 시연 GIF 및 영상
│   └── images/                  # 시스템 및 기술 설명 이미지
├── docs/
│   └── final_presentation.pdf
└── src/
    ├── README.md                # 실행 가이드
    ├── requirements.txt
    ├── docs/                    # 아키텍처 및 ROS 2 토픽
    ├── ros2_ws/
    │   └── src/cleanrobot_amr_navigation/
    ├── external_vision_ws/
    │   ├── scripts/
    │   └── src/yolo_pub/
    ├── simulator/
    │   └── cleanrobot_amr_d112/
    │       ├── scene/
    │       └── manipulator_integration/
    └── scripts/                 # 환경 점검·빌드·실행
```

| Source | Description |
| --- | --- |
| [cleanrobot_amr_navigation](src/ros2_ws/src/cleanrobot_amr_navigation) | Nav2 설정, 맵, LiDAR 필터, 주행 노드 |
| [yolo_pub](src/external_vision_ws/src/yolo_pub) | RGB-D YOLO 추론 및 3D 점군 발행 |
| [pnptest1.py](src/simulator/cleanrobot_amr_d112/manipulator_integration/cobot3_ws/rokey_cobot3/서영채/pnptest1.py) | 매니퓰레이터 PnP, PCA 파지 자세, 그리퍼 및 복귀 제어 |
| [manipulator_integration](src/simulator/cleanrobot_amr_d112/manipulator_integration) | 통합 USD, RMPflow 설정 및 수거 시나리오 |
| [scripts](src/scripts) | 통합 PC 실행 스크립트 |

---

## 8. Prerequisites & Installation

본 저장소에는 최종 프로젝트의 소스 코드, 주요 설정 및 시연 자료를 정리하였습니다. 용량이 큰 외부 3D 에셋과 학습 모델 가중치는 공개 저장소에서 제외하였으므로, 전체 시뮬레이션을 재현하려면 원본 배포 자료가 추가로 필요합니다.

- Ubuntu 22.04 / ROS 2 Humble
- NVIDIA Isaac Sim 5.1.0 및 CUDA 지원 NVIDIA GPU
- Nav2, RViz2, Fast DDS
- 외부 비전 환경의 PyTorch, Ultralytics, NumPy, OpenCV
- 원본 USD 참조 에셋 및 `finetune_v8n_best.pt`

자세한 원본 에셋 준비 방법, 빌드 및 실행 순서는 [실행 가이드](src/README.md)를 참고합니다. ROS 2 토픽 및 QoS 설정은 [Topic Flow](src/docs/topic_flow.md)와 [YOLO 패키지 문서](src/external_vision_ws/src/yolo_pub/README.md)에 정리하였습니다.

---

## 9. Team Contribution

| Name | Role |
| --- | --- |
| 전이준 | Team Leader, AMR 자율주행 및 로봇 노드 개발 |
| 김용범 | Project Manager, 로봇 구조 설계 및 Isaac Sim 맵 개발 |
| 강하빈 | Notion 문서 관리, 최종 발표 자료 제작 및 발표 |
| 김찬혁 | YOLO 모델 학습, AI Vision 및 비전 노드 개발 |
| **서영채** | **Manipulator 제어, 점군 기반 파지 자세 생성, 좌표계 정합 및 로봇 노드 개발** |

본 저장소는 팀 프로젝트 결과물을 개인 포트폴리오용으로 정리한 저장소입니다. 기존 제어·비전 구현은 유지하고 문서, 시연 자료 및 공개 범위를 정리하였습니다. 각 패키지의 기존 라이선스와 팀원별 기여도를 존중하며, 별도로 제공되는 외부 에셋은 해당 에셋의 이용 조건을 따릅니다.
