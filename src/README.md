# CleanRobot AMR + Manipulator — 실행 가이드

공원 환경에서 CleanRobot AMR이 쓰레기 지점을 순찰하고, 외부 RGB-D YOLO 결과로
정렬·접근한 뒤 M0609 매니퓰레이터가 캔과 플라스틱병을 수거·분류하는 Isaac Sim
프로젝트입니다. 외부 비전 PC용 `yolo_pub` 소스도 포함합니다.

이 문서는 최종 제출본의 실행 방법을 유지하되, GitHub 공개 범위에 맞추어 정리한 가이드입니다. 프로젝트 개요 및 시연은 [상위 README](../README.md)를 참고합니다.

![시스템 아키텍처](docs/system_architecture.png)

※ 그림의 외부 비전 소스 미포함 표기는 이전 배포 구성 기준입니다. 현재 소스는 포함하며 가중치는 별도로 준비합니다.

## 1. 검증 장비 및 환경

| 항목 | 검증 환경 |
|---|---|
| 장비 | MSI 노트북 |
| CPU | Intel Core Ultra 9 275HX |
| GPU | NVIDIA GeForce RTX 5080 Laptop GPU |
| 메모리 | 64 GB |
| 운영체제 | Ubuntu 22.04.5 LTS |
| Isaac Sim | 5.1.0 (`5.1.0-rc.19` 로컬 빌드) |
| Isaac Python | 3.11.13 |
| ROS 2 / ROS Python | Humble / Python 3.10.12 |
| 통신 | Fast DDS, ROS Domain ID `108` |

Isaac Sim과 ROS 2 자체는 포함하지 않는다. 통합 실행 PC와 외부 비전 PC에 ROS 2
Humble을 설치하고, 통합 실행 PC에는 Isaac Sim 5.1.0을 별도로 설치해야 한다.

### 시뮬레이션 장비

- CleanRobot 차동구동 AMR 및 탑재 분리수거함
- Doosan M0609 6축 매니퓰레이터
- RG2 2지 평행 그리퍼
- AMR 전면 및 손목 Intel RealSense D455 RGB-D 카메라
- 전방·후방 RPLIDAR S2E

## 2. 배포본 구성

```text
src/
├── README.md
├── requirements.txt
├── docs/                       시스템 아키텍처·플로우차트·토픽 계약
├── ros2_ws/src/                AMR Nav2 및 순찰·접근 ROS 2 패키지
├── external_vision_ws/src/     외부 PC용 RGB-D YOLO ROS 2 패키지
├── simulator/                  USD·URDF 설정, Isaac Python 및 매니퓰레이터 코드
└── scripts/                    통합 PC의 점검·빌드·실행 스크립트
```

모든 워크스페이스는 소스만 포함한다. `build/`, `install/`, `log/`, `__pycache__`,
Isaac Sim 프로그램은 포함하지 않는다.

### GitHub 공개 범위 및 원본 에셋 준비

GitHub에는 프로젝트 소스와 주요 설정을 포함하지만, 용량이 큰 외부 에셋과 모델 파일은
제외합니다. 따라서 GitHub에서 clone만 한 상태로는 전체 시뮬레이션을 실행할 수 없습니다.
최종 제출본을 보유한 경우 아래 경로에 원래 파일 구조 그대로 복원합니다.
원본이 없는 경우에는 팀의 배포 허가를 받아 필요한 자료를 별도로 확보해야 합니다.

| 원본에서 복원할 경로 (저장소 루트 기준) | 내용 |
| --- | --- |
| `src/simulator/cleanrobot_amr_d112/scene/robot/assets/` | Nova Carter·로봇 및 센서 참조 에셋 |
| `src/simulator/cleanrobot_amr_d112/scene/park/` | 공원 씬, 참조 USD 및 텍스처 |
| `src/simulator/cleanrobot_amr_d112/Models/` | 보행자 관련 에셋 |
| `src/simulator/cleanrobot_amr_d112/manipulator_integration/cobot3_ws/isaacpjt/M0609/doosan-robot2/` 아래 meshes 디렉터리 | 로봇 모델 참조 메시 |
| `src/external_vision_ws/src/yolo_pub/resource/finetune_v8n_best.pt` | 학습된 YOLO 가중치 |

최종 제출본의 `src/` 전체를 그대로 갖고 있는 로컬 작업 폴더라면 위 파일을 다시
다운로드할 필요가 없습니다. GitHub에 올라가지 않더라도 로컬 파일은 그대로 유지합니다.
외부 에셋과 가중치는 재배포 조건을 확인한 뒤 사용합니다.

- 실행 스크립트는 자신의 위치를 기준으로 경로를 계산합니다.
- Isaac Sim의 실제 설치 경로는 환경변수 `ISAAC_SIM_ROOT`로 지정합니다.
- ROS 2는 Ubuntu 22.04의 표준 `/opt/ros/humble` 설치를 사용합니다.
- USD의 상대 참조 경로가 유지되도록 원본 폴더 구조를 변경하지 않습니다.
- `OmniPBR.mdl`, `OmniGlass.mdl`은 Isaac Sim 설치본의 기본 재질입니다.
- 원본의 각종 실행·적재 파일을 복원하더라도 기존 라이선스 및 이용 조건을 유지해야 합니다.

주요 시뮬레이션 파일:

```text
simulator/cleanrobot_amr_d112/scene/cleanrobot_amr_d112.usda
simulator/cleanrobot_amr_d112/manipulator_integration/isaac_sim/
  Integrated_CleanRobot_Personal_D112/CleanRobot_Park.usda
simulator/cleanrobot_amr_d112/manipulator_integration/cobot3_ws/
  rokey_cobot3/서영채/pnptest1.py
```

## 3. 시스템 의존성

### 통합 실행 PC

```bash
sudo apt update
sudo apt install \
  python3-colcon-common-extensions python3-rosdep \
  ros-humble-navigation2 ros-humble-nav2-bringup \
  ros-humble-nav2-simple-commander \
  ros-humble-pointcloud-to-laserscan \
  ros-humble-rmw-fastrtps-cpp ros-humble-rviz2
```

통합 시뮬레이션 코드는 Isaac Sim 내장 `numpy`, `pxr`, `omni`, `isaacsim`을 사용하므로
별도 `pip install`을 하지 않는다.

### 외부 비전 PC

ROS 2 Humble 설치 후 GPU와 CUDA 조합에 맞는 CUDA 지원 PyTorch를 먼저 설치한다.
그 다음 의존성을 설치한다.

```bash
python3 -m pip install -r external_vision_ws/src/yolo_pub/requirements.txt
```

루트에서 `python3 -m pip install -r requirements.txt`를 실행해도 같은 의존성을
설치한다.

PyTorch 설치 명령은 환경마다 달라 고정하지 않는다. GPU 인식은 다음으로 확인한다.

```bash
python3 -c "import torch; print(torch.cuda.is_available()); print(torch.cuda.get_device_name(0) if torch.cuda.is_available() else 'CUDA unavailable')"
```

## 4. 최초 설정 및 빌드

아래의 `ISAAC_SIM_ROOT`에는 실제 설치본에서 `python.sh`가 있는 디렉터리를 지정합니다.
경로는 설치 방식에 따라 달라집니다. `00_check_environment.sh`는 통합 PC에 놓인
YOLO 가중치까지 점검하므로, 최초 점검 전에 원본 가중치를 복원해야 합니다.
실행 권한이 없는 경우 저장소의 `src`에서 `find . -name "*.sh" -type f -exec chmod +x {} +`를 실행합니다.

### 통합 실행 PC

```bash
cd ~/isaac-sim-cleanrobot/src
export ISAAC_SIM_ROOT=/IsaacSim/설치경로/isaacsim/_build/linux-x86_64/release
./scripts/00_check_environment.sh
./scripts/01_build_ros2.sh
```

### 외부 비전 PC

외부 PC에는 전체 배포본 또는 `external_vision_ws` 폴더만 복사해도 됩니다.
별도로 복사했다면 아래 cd 경로를 실제 위치에 맞게 변경합니다.
YOLO 가중치를 복원하고 Python 의존성을 설치한 뒤 빌드합니다.

```bash
cd ~/isaac-sim-cleanrobot/src/external_vision_ws
./scripts/01_build_yolo.sh
```

두 PC는 같은 네트워크에서 다음 설정을 사용합니다. 새 터미널에서도 같은 설정을 유지합니다.

```bash
export ROS_DOMAIN_ID=108
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
```

## 5. 실행 순서

기존 Isaac Sim·Nav2·제어 프로세스를 종료한 뒤 다음 순서로 실행한다.

### 통합 PC 터미널 1 — Isaac Sim + Manipulator PnP

```bash
cd ~/isaac-sim-cleanrobot/src
export ISAAC_SIM_ROOT=/IsaacSim/설치경로/isaacsim/_build/linux-x86_64/release
./scripts/10_run_isaac_pnp_people.sh
```

사람 없는 시험은 다음 스크립트를 대신 사용한다.

```bash
./scripts/11_run_isaac_pnp_no_people.sh
```

### 통합 PC 터미널 2 — Nav2

```bash
cd ~/isaac-sim-cleanrobot/src
./scripts/20_run_nav2.sh
```

RViz에서 Navigation과 Localization이 `active`가 될 때까지 기다린다.

### 외부 비전 PC — YOLO

```bash
cd ~/isaac-sim-cleanrobot/src/external_vision_ws
./scripts/10_run_yolo.sh
```

### 통합 PC 터미널 3 — 순찰·수거 제어

```bash
cd ~/isaac-sim-cleanrobot/src
./scripts/30_run_two_trash_control.sh
```

## 6. 전체 동작 흐름

![메인 작업 플로우차트](docs/operation_flowchart.png)

로봇팔이 쓰레기를 검출하면 같은 지점에서 수거·분류 후 다시 탐지합니다. 더 이상
쓰레기가 검출되지 않을 때 AMR이 후진하고 다음 웨이포인트로 이동합니다.
최종 통합 실행 스크립트는 지정된 두 수거 지점을 방문한 후 경유지를 역순으로 이동하여 Home으로 복귀합니다.

## 7. 외부 YOLO 인터페이스

외부 비전 패키지:

```text
external_vision_ws/src/yolo_pub
```

기본 모델 (원본에서 복원, GitHub 미포함):

```text
external_vision_ws/src/yolo_pub/resource/finetune_v8n_best.pt
```

주요 입력:

| 토픽 | 용도 |
|---|---|
| `/front_stereo_camera/amr/rgb` | AMR RGB |
| `/front_stereo_camera/amr/depth` | AMR Depth |
| `/robot_arm/rgb` | 손목 RGB |
| `/robot_arm/depth` | 손목 Depth |
| `/cobot3/wrist_camera/depth/camera_info` | 손목 카메라 내부 파라미터 |

주요 출력:

| 토픽 | 타입 | 용도 |
|---|---|---|
| `/amr/trash_target` | `std_msgs/String` | AMR bbox·거리 JSON |
| `/robot_arm/trash_points/class_0` | `sensor_msgs/PointCloud2` | 캔 점군 |
| `/robot_arm/trash_points/class_2` | `sensor_msgs/PointCloud2` | 플라스틱 점군 |

자세한 토픽·QoS·모델 설정은
[`external_vision_ws/src/yolo_pub/README.md`](external_vision_ws/src/yolo_pub/README.md)와
[`docs/topic_flow.md`](docs/topic_flow.md)를 참고한다.

## 8. 정상 확인

```bash
cd ~/isaac-sim-cleanrobot/src
source /opt/ros/humble/setup.bash
source ros2_ws/install/setup.bash
export ROS_DOMAIN_ID=108
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
ros2 topic list
```

최소 확인 토픽:

```text
/clock  /tf  /tf_static  /odom  /map
/cobot3/front/scan  /cobot3/rear/scan
/front_stereo_camera/amr/rgb  /front_stereo_camera/amr/depth
/robot_arm/rgb  /robot_arm/depth
/cmd_vel_nav  /cmd_vel
/amr/trash_target
/robot_arm/trash_points/class_0  /robot_arm/trash_points/class_2
/amr/arm_alignment_complete  /robot_arm/task_complete
```
