#!/usr/bin/env bash
set -Eeuo pipefail

media_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_url='http://192.168.110.161:3000/Lweb/ViveDualArm.git'
repo_dir="$HOME/ViveDualArm"
conda_prefix="$HOME/miniconda3"
installer="$media_dir/Miniconda3-latest-Linux-x86_64.sh"
checksum='76cf791877078e74410f64e5c2ef7da4e217fd7a433c2c3674c9d9695225c3bb'

set -o pipefail
die() { echo "$*" >&2; exit 1; }
mode=${1:-install}
case "$mode" in
  --help|-h) echo 'bash bootstarp_new.sh [install|--system|--check|--web|--error]
install 每次新建独立环境，使用 ~/ViveDualArm 当前代码，缺失时克隆默认分支。
--system 在 Ubuntu 26.04 新机上额外安装系统依赖和 Steam，然后执行安装。
--check 复测上次成功的环境。--web 启动并记录日志。--error 显示本机服务错误。'; exit 0;;
  install|--system|--check|--web|--error) ;;
  *) die '请查看 --help';;
esac
(( $# <= 1 && EUID != 0 )) || die '请用普通用户执行，最多一个参数'
state="$HOME/.local/share/vive-calibration"
mkdir -p -m 700 "$state"
stage=准备
trap 'echo "失败阶段 $stage，脚本行号 $LINENO" >&2' ERR
if [[ $mode == --system ]]; then
source /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 26.04 && $(uname -m) == x86_64 ]] || die '系统安装仅支持 Ubuntu 26.04 x86_64'
stage='安装 Git、系统依赖和原生 Steam'
printf '%s\n' "$stage"
sudo apt-get update
sudo apt-get install -y git ca-certificates libgl1 libglib2.0-0t64 software-properties-common
if ! dpkg --print-foreign-architectures | grep -Fx i386 >/dev/null; then
    sudo dpkg --add-architecture i386
fi
sudo add-apt-repository -y --no-update multiverse
sudo apt-get update
sudo apt-get install -y steam-installer
dpkg-query -W steam-installer


fi
unset PYTHONPATH PYTHONHOME
export PYTHONNOUSERSITE=1 PYTHONFAULTHANDLER=1
if [[ $mode == install || $mode == --system ]]; then
# 优先复用本机 Conda，同时支持未执行 conda init 的新机器。
if [[ -x $conda_prefix/bin/conda ]]; then
    conda_bin="$conda_prefix/bin/conda"
else
    conda_bin=$(type -P conda || true)
fi
if [[ -z $conda_bin ]]; then
    [[ ! -e $conda_prefix && ! -L $conda_prefix ]] ||
        die "发现不完整的 Miniconda 目录 $conda_prefix，请先核对并移开它。"
    [[ -f $installer ]] || die "请将 Miniconda 安装包放到脚本同目录：$installer"
    printf '%s  %s\n' "$checksum" "$installer" | sha256sum --check --status ||
        die 'Miniconda 安装包 SHA-256 不匹配。'
fi


stage='安装或复用 Miniconda'
if [[ -z $conda_bin ]]; then
    bash "$installer" -b -p "$conda_prefix"
    conda_bin="$conda_prefix/bin/conda"
fi


stage=准备项目
if [[ ! -e $repo_dir && ! -L $repo_dir ]]; then
    git -c credential.helper= clone -- "$repo_url" "$repo_dir"
fi
cd "$repo_dir"
[[ -f environment.yml && -f vision/calibrate_camera_intrinsics.py ]] || die '请检查 ~/ViveDualArm 项目目录'
git rev-parse HEAD 2>/dev/null || echo '本地源码目录'
base=$(mktemp -d "$state/build.XXXXXXXX")
prefix="$base/env"
echo "新环境 $prefix"
stage=创建独立环境
"$conda_bin" env create -p "$prefix" -f environment.yml -y
else
[[ -f $state/current ]] || die '请先运行 bash bootstarp_new.sh'
mapfile -t saved < "$state/current"
conda_bin=${saved[0]}
prefix=${saved[1]}
cd "$repo_dir"
fi
run_python() { "$conda_bin" run --no-capture-output -p "$prefix" python -u "$@"; }
if [[ $mode == --error ]]; then
run_python -c '
import json,urllib.request
d=json.load(urllib.request.urlopen("http://127.0.0.1:8765/api/state",timeout=5))
for k in ("state","calibration_error","error","workspace"): print(k,d.get(k))'
exit
fi
if [[ $mode == --web ]]; then
log=$(mktemp "$state/web.XXXXXXXX")
echo "WebUI 日志 $log"
run_python data-collection/collect_dual_arm.py --web 2>&1 | tee "$log"
exit
fi
stage=依赖检查
run_python -m pip check
stage=标定接口测试
run_python -c '
import sys,cv2,numpy as np,yaml
from importlib.metadata import distributions
from vision.calibrate_camera_intrinsics import CharucoBoardConfig
print(sys.executable,sys.version,cv2.__file__,cv2.__version__,np.__version__,yaml.__version__)
packages=[(p.name,p.version) for p in distributions() if p.name.lower() in ("opencv-python","opencv-python-headless","opencv-contrib-python","opencv-contrib-python-headless")]
print(packages)
if len(packages)>1: raise RuntimeError("发现多个 OpenCV 包")
board=CharucoBoardConfig().create_board(cv2)
img=board.generateImage((1200,900),marginSize=40)
_,ids,_,_=cv2.aruco.CharucoDetector(board).detectBoard(img)
if ids is None or len(ids)<4: raise RuntimeError("模拟标定板检测失败")
if not cv2.imencode(".jpg",img)[0]: raise RuntimeError("JPEG 编码失败")
print("ChArUco 检测通过",len(ids))'
stage=网页入口检查
help_output=$(run_python data-collection/collect_dual_arm.py --help)
[[ $help_output == *--web* ]] || die '缺少 --web'
if [[ $mode != --check ]]; then
printf '%s\n' "$conda_bin" "$prefix" > "$base/current"
mv -fT "$base/current" "$state/current"
fi
echo '软件检查通过。请运行 bash bootstarp_new.sh --web，在网页选择六相机触觉。'
