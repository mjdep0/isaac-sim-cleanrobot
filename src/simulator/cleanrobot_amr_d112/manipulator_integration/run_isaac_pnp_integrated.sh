#!/usr/bin/env bash
set -euo pipefail

INTEGRATION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -z "${ISAAC_SIM_ROOT:-}" ]]; then
    echo "ERROR: Isaac Sim release 경로를 ISAAC_SIM_ROOT로 지정하세요." >&2
    exit 2
fi
if [[ ! -x "$ISAAC_SIM_ROOT/python.sh" ]]; then
    echo "ERROR: $ISAAC_SIM_ROOT/python.sh를 찾을 수 없습니다." >&2
    exit 2
fi
ROS2_BRIDGE_LIB="$ISAAC_SIM_ROOT/exts/isaacsim.ros2.bridge/humble/lib"
PNPTEST="$INTEGRATION_ROOT/cobot3_ws/rokey_cobot3/서영채/pnptest1.py"

env \
    -u PYTHONPATH \
    -u OLD_PYTHONPATH \
    -u AMENT_PREFIX_PATH \
    -u COLCON_PREFIX_PATH \
    -u CMAKE_PREFIX_PATH \
    ROS_DISTRO=humble \
    ROS_DOMAIN_ID=108 \
    RMW_IMPLEMENTATION=rmw_fastrtps_cpp \
    LD_LIBRARY_PATH="$ROS2_BRIDGE_LIB" \
    CLEANROBOT_INTEGRATION_ROOT="$INTEGRATION_ROOT" \
    COBOT3_WS_ROOT="$INTEGRATION_ROOT/cobot3_ws" \
    "$ISAAC_SIM_ROOT/python.sh" "$PNPTEST"
