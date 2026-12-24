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
name=vive-dual-arms
mode=${1:-install}
paths() {
cat <<EOF
标定迁移（仅限同一套设备、对应左右侧和采集分辨率）
网页内参放到 $repo_dir/tmp/umi-web/ 下，文件名 gripper_left.yaml 和 gripper_right.yaml
录制角色使用 recording_left.yaml 和 recording_right.yaml。命令行默认目录 $repo_dir/tmp/intrinsics/
网页夹爪宽度 gripper_width.yaml、双腕 camera_tracker_alignment.yaml、六相机 tactile_alignment.yaml 放在 tmp/umi-web/。
换机请重新核对设备路径和 Tracker 绑定。不要复制旧 vision.yaml，网页会重新生成。
如果已有旧内参，停止网页后可执行（修改 OLD 为旧项目或备份根目录）：
  OLD=/path/to/backup
  mkdir -p "$repo_dir/tmp/umi-web"
  cp -n "\$OLD"/tmp/umi-web/gripper_{left,right}.yaml "$repo_dir/tmp/umi-web/"
若来自命令行，把来源中的 umi-web 换为 intrinsics。已有目标文件会跳过。
外参在 robot/calibration/，与新版逐项核对后再迁移。首次使用无需创建空文件。
EOF
}
case "$mode" in
  -h|--help) echo 'bash bootstarp_new.sh [install|--update|--system|--rebuild|--paths|--check|--web|--error]
默认或 --update 更新内网默认分支并检查同名环境。更新前关闭网页和采集程序。
--system 额外安装 Ubuntu 26.04 系统组件及 Steam
--rebuild 用本地代码重建同名环境，删除前确认
--paths 迁移说明   --check 本地检查   --web 检查后启动   --error 查询运行中的服务'; exit 0;;
  --paths) paths; exit 0;;
  install|--update|--system|--rebuild|--check|--web|--error) ;;
  *) die '请查看 --help';;
esac
(( $# <= 1 && EUID != 0 )) || die '请用普通用户执行，最多一个参数'
state="$HOME/.local/share/vive-calibration"
mkdir -p -m 700 "$state"
stage=准备
trap 'echo "若环境检查失败，可用 bash bootstarp_new.sh --rebuild。失败阶段 $stage，脚本行号 $LINENO" >&2' ERR
if [[ $mode == --error ]]; then
    python3 -c '
import json,urllib.request
d=json.load(urllib.request.urlopen("http://127.0.0.1:8765/api/state",timeout=5))
for k in ("state","calibration_error","error","workspace"): print(k,d.get(k))'
    exit
fi
exec 9>"$state/deploy.lock"
flock -n 9 || die '请先关闭本脚本启动的网页或等待安装结束'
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
# 优先复用本机 Conda，同时支持未执行 conda init 的新机器。
if [[ -x $conda_prefix/bin/conda ]]; then
    conda_bin="$conda_prefix/bin/conda"
else
    conda_bin=$(type -P conda || true)
fi
if [[ -z $conda_bin && $mode == @(--web|--check) ]]; then die '请先安装 Conda'; fi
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

run_python() { "$conda_bin" run --no-capture-output -n "$name" python -u "$@"; }
update=false
case "$mode" in install|--system|--update) update=true;; esac
stage=准备项目
if $update && [[ ! -e $repo_dir && ! -L $repo_dir ]]; then
    git -c credential.helper= clone -- "$repo_url" "$repo_dir"
    update=false
    paths
fi
cd "$repo_dir"
if $update || [[ $mode == --rebuild ]]; then
    paths
    backup=$(mktemp -d "$state/backup-$(date +%Y%m%d-%H%M%S).XXXXXX")
    echo "备份目录 $backup"
    for f in tmp/*.yaml tmp/*.yml tmp/{umi-web,intrinsics}/*.{yaml,yml} robot/calibration/*.{yaml,yml}; do
        [[ -f $f ]] || continue
        cp -L --parents -- "$f" "$backup/"
        echo "已备份 $f"
    done
fi
if $update; then
    stage=同步内网默认分支
    [[ $(git rev-parse --show-toplevel) == "$(pwd -P)" ]] || die '请核对 Git 项目根目录'
    [[ $(git remote get-url origin) == "$repo_url" ]] || die 'origin 地址不匹配，请先核对'
    git diff --quiet HEAD -- || die '存在未提交修改，请先保存改动'
    git fetch origin HEAD
    target=$(git rev-parse FETCH_HEAD)
    branch=$(git symbolic-ref --short -q HEAD || true)
    if [[ -n $branch ]]; then
        default=$(git ls-remote --symref origin HEAD | awk '$1=="ref:" {sub(/^refs\/heads\//,"",$2);print $2}')
        [[ $branch == "$default" ]] || die "当前分支 $branch，远端默认分支 $default，请核对"
    fi
    git merge-base --is-ancestor HEAD "$target" || die '本地提交超前或已分叉，保留原代码'
    [[ -z $(git ls-tree -r --name-only "$target" -- tmp/) ]] || die '新版开始跟踪 tmp，请人工核对'
    echo "更新前 $(git rev-parse HEAD) → $target"
    git --no-pager diff HEAD "$target" -- environment.yml requirements.txt 'deployment/requirements*.txt'
    git merge --ff-only "$target"
fi
[[ -f environment.yml && -f requirements.txt && -f vision/calibrate_camera_intrinsics.py ]] || die '缺少安装或标定文件'
git rev-parse HEAD 2>/dev/null || echo 本地源码
fingerprint=$(sha256sum environment.yml requirements.txt deployment/requirements*.txt | sha256sum)
stamp="$state/$name.sha256"
stage=环境版本核对
grep -Ei 'python=|numpy=|opencv|pyyaml|scipy|casadi|pinocchio' environment.yml requirements.txt || true
reuse=no
if [[ $mode == --rebuild || $mode == install || $mode == --system || $mode == --update ]]; then
    listing=$("$conda_bin" env list)
    if awk -v n="$name" '$1==n {found=1} END {exit !found}' <<< "$listing"; then
        if [[ $mode == --rebuild || ! -f $stamp || $(cat "$stamp") != "$fingerprint" ]]; then
            [[ ${CONDA_DEFAULT_ENV:-} != "$name" && ${CONDA_PREFIX:-} != */"$name" ]] || die '请先运行 conda deactivate 后重试'
            echo "首次接管、依赖变更或请求重建。将删除 $name 及其额外包。请先停止使用该环境的程序。"
            awk -v n="$name" '$1==n' <<< "$listing"
            read -r -p "输入 $name 确认重建，回车取消：" answer || die '未确认，保留旧环境'
            [[ $answer == "$name" ]] || die '保留原环境，代码可能已更新'
            if [[ -z ${backup:-} ]]; then backup=$(mktemp -d "$state/backup.XXXXXXXX"); echo "$backup"; fi
            "$conda_bin" env export -n "$name" > "$backup/previous-environment.yml"
            "$conda_bin" env remove -n "$name" -y
        else
            echo '依赖文件未变，复用同名环境并运行检查'
            reuse=yes
        fi
    fi
    if [[ ${reuse:-no} != yes ]]; then
        : > "$stamp"
        stage=创建同名环境
        "$conda_bin" env create -n "$name" -f environment.yml -y
    fi
elif [[ ! -f $stamp || $(cat "$stamp") != "$fingerprint" ]]; then
    die '环境尚未验证或依赖已变，请执行 --update 或 --rebuild'
fi
stage=依赖检查
run_python -m pip check
stage=标定接口测试
run_python -c '
import sys,cv2,numpy as np,yaml
from importlib.metadata import distributions
from vision.calibrate_camera_intrinsics import CharucoBoardConfig
print(sys.executable,sys.version,cv2.__file__,cv2.__version__,np.__version__,yaml.__version__)
from pathlib import Path
import re
from importlib.metadata import version
try:
    from packaging.requirements import Requirement
except ImportError:
    from pip._vendor.packaging.requirements import Requirement
for line in Path("environment.yml").read_text().splitlines():
    pin=re.fullmatch(r"\s*-\s+python=([\d.]+)\s*",line)
    if pin and not (sys.version.split()[0]+".").startswith(pin[1]+"."):
        raise RuntimeError("Python 版本要求 "+pin[1])
for line in Path("requirements.txt").read_text().splitlines():
    if re.match(r"(?i)^(numpy|opencv-python|pyyaml)\b",line):
        req=Requirement(line)
        actual=version(req.name)
        print(req,"实际",actual)
        if actual not in req.specifier: raise RuntimeError(str(req)+" 版本不匹配")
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
if [[ $mode == --web ]]; then
log=$(mktemp "$state/web.XXXXXXXX")
echo "WebUI 日志 $log"
run_python data-collection/collect_dual_arm.py --web 2>&1 | tee "$log"
exit
elif [[ $mode != --check ]]; then
    echo "$fingerprint" > "$stamp"
    echo '验证通过。运行 bash bootstarp_new.sh --web'
fi
