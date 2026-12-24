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
  -h|--help) echo 'bash bootstarp_new.sh [install|--update|--system|--pack|--offline|--verify|--rebuild|--paths|--check|--web|--error]
默认或 --update 更新内网默认分支并检查同名环境。更新前关闭网页和采集程序。
--system 额外安装 Ubuntu 26.04 系统组件及 Steam
--rebuild 用本地代码重建同名环境，替换前确认，保留旧环境
--pack 制作 B 盘，--verify 校验，--offline 离线安装或重装
--paths 迁移说明   --check 本地检查   --web 检查后启动   --error 查询运行中的服务'; exit 0;;
  --paths) paths; exit 0;;
  install|--update|--system|--pack|--offline|--verify|--rebuild|--check|--web|--error) ;;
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

kit="$media_dir/offline-packages"
export PIP_RETRIES=8 PIP_DEFAULT_TIMEOUT=120 CONDA_REMOTE_MAX_RETRIES=5
export PIP_CACHE_DIR="$HOME/.cache/vive-pip"
platform() { . /etc/os-release; echo "$ID-$VERSION_ID-$(uname -m)"; }
files=(conda/runtime.tar.gz git/project.bundle pip/versions.json checksums/platform checksums/commit)
check_installer() {
    printf '%s  %s\n' "$checksum" "$installer" | sha256sum --check
}
verify() (
    check_installer
    cd "$kit"
    [[ $(awk '{print $2}' checksums/SHA256SUMS) == "$(printf '%s\n' "${files[@]}")" ]] || die '清单不完整'
    sha256sum --check --strict checksums/SHA256SUMS
    [[ $(cat checksums/platform) == "$(platform)" ]] || die '操作系统版本或架构不匹配'
    [[ $(git bundle list-heads git/project.bundle HEAD | cut -d' ' -f1) == "$(cat checksums/commit)" ]] || die '源码提交不匹配'
)
if [[ $mode == --offline || $mode == --verify ]]; then
    stage=离线校验
    verify
    if [[ $mode == --verify ]]; then exit 0; fi
    export CONDA_OFFLINE=true PIP_NO_INDEX=1
fi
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

validate() {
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
}
fingerprint_of() { sha256sum environment.yml requirements.txt deployment/requirements*.txt | sha256sum; }
stamp="$state/$name.sha256"
case "$mode" in
--pack|--web|--check)
    cd "$repo_dir"
    [[ -s $stamp && $(cat "$stamp") == "$(fingerprint_of)" ]] || die '请先 --update 或 --rebuild'
    validate
    if [[ $mode == --web ]]; then
        log=$(mktemp "$state/web.XXXXXXXX")
        echo "WebUI 日志 $log"
        run_python data-collection/collect_dual_arm.py --web 2>&1 | tee "$log"
    elif [[ $mode == --pack ]]; then
        stage=打包
        command -v conda-pack >/dev/null || die '请先安装 conda-pack'
        if [[ ! -e $installer ]]; then
            curl --retry 5 -fSL -C - https://repo.anaconda.com/miniconda/Miniconda3-py314_26.9.4-1-Linux-x86_64.sh -o "$installer.part"
            printf '%s  %s\n' "$checksum" "$installer.part" | sha256sum --check
            mv "$installer.part" "$installer"
        fi
        check_installer
        git diff --quiet HEAD -- || die '先核对本地修改'
        [[ $(git remote get-url origin) == "$repo_url" ]] || die '项目来源不匹配'
        [[ ! -e $kit/checksums/SHA256SUMS ]] || die '请使用新的空白部署目录，以免覆盖已有离线包'
        mkdir -p "$kit"/{pip,conda,git,checksums}
        run_python -m pip list --format=json > "$kit/pip/versions.json"
        git rev-parse HEAD > "$kit/checksums/commit"
        platform > "$kit/checksums/platform"
        git bundle create "$kit/git/project.bundle" HEAD
        conda-pack -p "$("$conda_bin" info --base)/envs/$name" -o "$kit/conda/runtime.tar.gz" --force
        (cd "$kit"; sha256sum "${files[@]}" > checksums/manifest.tmp; mv checksums/manifest.tmp checksums/SHA256SUMS)
        verify
    fi
    exit 0;;
esac
stage=准备项目
source_url="$repo_url"
if [[ $mode == --offline ]]; then source_url="$kit/git/project.bundle"; fi
fresh=no
if [[ ! -e $repo_dir && ! -L $repo_dir ]]; then
    [[ $mode != --rebuild ]] || die '本机无项目，请先安装'
    if [[ $mode == --offline ]]; then
        git clone --no-checkout "$source_url" "$repo_dir"
        git -C "$repo_dir" fetch "$source_url" HEAD
        git -C "$repo_dir" checkout --detach FETCH_HEAD
        git -C "$repo_dir" remote set-url origin "$repo_url"
    else
        git -c credential.helper= clone -- "$repo_url" "$repo_dir"
    fi
    fresh=yes
fi
cd "$repo_dir"
    paths
    backup=$(mktemp -d "$state/backup-$(date +%Y%m%d-%H%M%S).XXXXXX")
    echo "备份目录 $backup"
    for f in tmp/*.yaml tmp/*.yml tmp/{umi-web,intrinsics}/*.{yaml,yml} robot/calibration/*.{yaml,yml}; do
        [[ -f $f ]] || continue
        cp -L --parents -- "$f" "$backup/"
        echo "已备份 $f"
    done

stage=核对代码
target=$(git rev-parse HEAD)
if [[ $mode != --rebuild ]]; then
    [[ $(git rev-parse --show-toplevel) == "$(pwd -P)" ]] || die '请核对 Git 项目根目录'
    [[ $(git remote get-url origin) == "$repo_url" ]] || die 'origin 地址不匹配，请先核对'
    git diff --quiet HEAD -- || die '存在未提交修改，请先保存改动'

    if [[ $fresh == no ]]; then
        git fetch "$source_url" HEAD
        target=$(git rev-parse FETCH_HEAD)
        branch=$(git symbolic-ref --short -q HEAD || true)
        if [[ -n $branch && $mode != --offline ]]; then
        default=$(git ls-remote --symref origin HEAD | awk '$1=="ref:" {sub(/^refs\/heads\//,"",$2);print $2}')
        [[ $branch == "$default" ]] || die "当前分支 $branch，远端默认分支 $default，请核对"
    fi
    fi
    git merge-base --is-ancestor HEAD "$target" || die '本地提交超前或已分叉，保留原代码'
    [[ -z $(git ls-tree -r --name-only "$target" -- tmp/) ]] || die '新版开始跟踪 tmp，请人工核对'
    echo "更新前 $(git rev-parse HEAD) → $target"
    git --no-pager diff HEAD "$target" -- environment.yml requirements.txt 'deployment/requirements*.txt'
fi
if [[ $mode == --offline ]]; then
    [[ $target == "$(cat "$kit/checksums/commit")" ]] || die '源码提交不一致'
fi
# 独立检查目标提交，验证成功后才快进现有工作区。
if [[ $target != "$(git rev-parse HEAD)" ]]; then
    preview=$(mktemp -d "$state/preview.XXXXXXXX")
    git archive "$target" | tar -x -C "$preview"
    cd "$preview"
fi
[[ -f environment.yml && -f requirements.txt && -f vision/calibrate_camera_intrinsics.py ]] || die '缺少安装或标定文件'

fingerprint=$(fingerprint_of)
stage=环境版本核对
grep -Ei 'python=|numpy=|opencv|pyyaml|scipy|casadi|pinocchio' environment.yml requirements.txt || true

base=$("$conda_bin" info --base)
prefix="$base/envs/$name"
mkdir -p "$base/envs"
[[ ! -L $prefix && -w $base/envs ]] || die '请核对 Conda 环境目录及权限'
listing=$("$conda_bin" env list)
found=$(awk -v n="$name" '$1==n {print $NF}' <<< "$listing")
[[ -z $found || $found == "$prefix" ]] || die "检测到自定义环境目录 $found，请人工核对"
saved=
changing=no
restore() {
    rc=$?
    if [[ $changing == yes ]]; then
        if [[ -e $prefix ]]; then mv -T "$prefix" "$slot/failed" || return 1; fi
        if [[ -n $saved ]]; then mv -T "$saved" "$prefix"; echo '已恢复旧环境'; fi
    fi
    if [[ -n ${preview:-} && $preview == "$state"/preview.???????? ]]; then rm -rf -- "$preview"; fi
    exit "$rc"
}
trap restore EXIT
trap 'exit 130' INT TERM
if [[ $mode == --offline || $mode == --rebuild || ! -d $prefix || ! -s $stamp || $(cat "$stamp") != "$fingerprint" ]]; then
    stage=准备环境
    [[ ${CONDA_DEFAULT_ENV:-} != "$name" && ${CONDA_PREFIX:-} != "$prefix" ]] || die '请先 conda deactivate'
    slot=$(mktemp -d "$base/envs/.vive-save.XXXXXXXX")
    if [[ -e $prefix ]]; then
        [[ -f $prefix/conda-meta/history ]] || die "目标目录不是有效环境 $prefix"
        echo "将保留旧环境于 $slot/previous，请先退出所有采集进程"
        read -r -p "输入 $name 确认替换：" answer || die '已取消'
        [[ $answer == "$name" ]] || die '已取消'
        saved="$slot/previous"
        mv -T "$prefix" "$saved"
    fi
    changing=yes
    if [[ $mode == --offline ]]; then
        stage=还原离线环境
        mkdir "$prefix"
        tar -xzf "$kit/conda/runtime.tar.gz" -C "$prefix"
        PATH="$prefix/bin:$PATH" "$prefix/bin/python" "$prefix/bin/conda-unpack"
        run_python -m pip list --format=json > "$backup/installed.json"
        python3 - "$kit/pip/versions.json" "$backup/installed.json" <<'PY'
import sys,json
def versions(path):
    with open(path) as f:
        return {p["name"].lower():p["version"] for p in json.load(f)}
if versions(sys.argv[1]) != versions(sys.argv[2]):
    raise SystemExit("离线环境包版本与制作机不一致")
PY
    else
        stage=联网创建同名环境
        "$conda_bin" env create -p "$prefix" -f environment.yml -y
    fi
else
    echo '依赖清单未变，复用环境'
fi
validate
cd "$repo_dir"
if [[ -n ${preview:-} ]]; then git merge --ff-only "$target"; fi
changing=no
echo "$fingerprint" > "$stamp"
echo '检查通过。运行 bash bootstarp_new.sh --web'
