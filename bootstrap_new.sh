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
mode=--menu
if (( $# )); then mode=$1; fi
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
# Only the USB UMI collection stack. Never pass robot/deployment includes to pip.
umi_spec() {
    python3 - <<'PY'
from pathlib import Path
import re, json
env=Path("environment.yml").read_text()
req=Path("requirements.txt").read_text()
robot=Path("deployment/requirements-robot.txt").read_text()
def one(pattern,text):
    hits=re.findall(pattern,text,re.M|re.I)
    if len(hits)!=1:
        raise SystemExit("采集依赖格式已变，请核对 "+pattern)
    return hits[0]
python=one(r"^\s*-\s+(python=\d+\.\d+(?:\.\d+)?)\s*$",env)
pip=one(r"^\s*-\s+(pip[<>=,.0-9]+)\s*$",env)
pins=[one(r"^("+pkg+r"==[0-9.a-z]+)\s*$",req) for pkg in
      ("numpy","opencv-python","PyYAML","openvr","pupil-apriltags")]
pins.extend([one(r"^(scipy[<>=,.0-9]+)\s*$",robot),"av==12.3.0","packaging"])
print("channels: [conda-forge, nodefaults]")
print("dependencies:")
for pkg in (python,pip):
    print("  - "+json.dumps(pkg))
print("  - pip:")
for pkg in pins:
    print("      - "+json.dumps(pkg))
print("variables: {PYTHONNOUSERSITE: '1'}")
PY
}
fingerprint_of() { umi_spec | sha256sum; }
self="$media_dir/bootstrap_new.sh"
vr=${STEAMVR_DIR:-"$HOME/.steam/steam/steamapps/common/SteamVR"}
webdir="$repo_dir/tmp/umi-web"

check_vr() {
    python3 - "$vr" <<'PY'
import sys,json,pathlib
root=pathlib.Path(sys.argv[1])
for f,key,expected in [
 ("resources/settings/default.vrsettings","steamvr",dict(requireHmd=False,forcedDriver="null",activateMultipleDrivers=True,enableHomeApp=False)),
 ("drivers/null/resources/settings/default.vrsettings","driver_null",dict(enable=True))]:
    try:
        settings=json.loads((root/f).read_text())[key]
        if not all(settings[k]==v for k,v in expected.items()): sys.exit(1)
    except (OSError,ValueError,KeyError,TypeError): sys.exit(1)
PY
}
steam_guide() {
    echo '打开 Steam 登录，搜索并安装 SteamVR。首次启动完成初始化后，完全退出 SteamVR。'
    echo "当前 SteamVR 目录 $vr"
    read -r -p '按回车使用上方目录，或输入 SteamVR 绝对路径，输入 q 返回：' path || return 1
    [[ $path != q ]] || return 0
    vr=${path:-$vr}
    [[ -f $vr/resources/settings/default.vrsettings ]] || die '未找到 SteamVR 配置，请先完成初始化'
    if check_vr; then
        echo '无头显配置已符合要求'
    else
        read -r -p '确认已退出 SteamVR，输入 y 备份并配置无头显模式：' answer || return 1
        [[ $answer == y ]] || return 0
        bash "$media_dir/configure-steamvr.sh" "$vr"
        check_vr || die 'SteamVR 配置复核失败'
    fi
    echo '重新启动 SteamVR，打开两台基站，插入接收器并逐只配对。核对左右 LHR 序列号与实时追踪，保持 SteamVR 运行。'
    echo '固定左右 USB 插口，关闭其他相机预览程序。返回菜单选 9 启动网页。'
}
show_status() {
    local c envdir='' f left=no right=no steam=no
    echo '========== ViveDualArm UMI 轻量采集机 =========='
    echo "系统 $(platform)"
    if command -v steam >/dev/null || [[ -x $HOME/.steam/steam/steam.sh ]]; then steam=yes; fi
    echo "Steam 启动器 $steam"
    if check_vr; then echo 'SteamVR 无头显配置通过'; else echo "SteamVR 未配置或未找到 $vr"; fi
    if pgrep -u "$UID" -x vrserver >/dev/null; then echo 'vrserver 正在运行，追踪状态请在 SteamVR 中确认'; else echo 'vrserver 未运行'; fi
    c="$conda_prefix/bin/conda"
    if [[ ! -x $c ]]; then c=$(type -P conda || true); fi
    if [[ -n $c ]]; then
        echo "Conda $c"
        envdir=$("$c" info --base 2>/dev/null || true)
        if [[ -n $envdir ]]; then envdir="$envdir/envs/$name"; fi
    else echo '未找到 Conda'; fi
    if [[ -d $repo_dir/.git || -f $repo_dir/.git ]]; then
        git -C "$repo_dir" log -1 --format='本地代码 %h %cs' || echo '无法读取代码提交'
        if [[ $mode == --status ]]; then
            local remote
            if remote=$(GIT_TERMINAL_PROMPT=0 timeout 6 git -c credential.helper= ls-remote "$repo_url" HEAD 2>/dev/null) && [[ -n $remote ]]; then
                if [[ ${remote%%[[:space:]]*} == "$(git -C "$repo_dir" rev-parse HEAD)" ]]; then echo '与远程默认提交一致'; else echo '远程提交不同，请用更新命令核对'; fi
            else echo '远程版本未知，可能需要认证或连接内网'; fi
        fi
    else echo '未找到采集 Git 工作区'; fi
    if [[ -n $envdir && -x $envdir/bin/python ]]; then
        echo "已发现 $name"
        if [[ -f $repo_dir/environment.yml && -s $state/$name.sha256 ]]; then
            if current=$(cd "$repo_dir" && fingerprint_of) && [[ $current == "$(cat "$state/$name.sha256")" ]]; then
                echo '依赖清单与上次验收一致，实际版本请选 8 检查'
            else echo '依赖清单已变，建议选 2 更新'; fi
        else echo '未找到验收记录，请选 2 接管已有环境'; fi
        "$envdir/bin/python" -s -c 'import cv2,numpy,sys; print("Python",sys.version.split()[0],"OpenCV",cv2.__version__,"NumPy",numpy.__version__)' 2>/dev/null || echo '核心包导入异常，建议选 8 诊断'
    else envdir=''; echo "未找到标准 $name 环境"; fi
    for f in gripper_left gripper_right gripper_width tactile_alignment camera_tracker_alignment; do
        if [[ -s $webdir/$f.yaml ]]; then echo "$f.yaml 已存在"; else echo "$f.yaml 未找到或为空"; fi
    done
    if [[ -s $webdir/gripper_left.yaml ]]; then left=yes; fi
    if [[ -s $webdir/gripper_right.yaml ]]; then right=yes; fi
    if [[ -f $media_dir/offline-packages/checksums/SHA256SUMS ]]; then echo '已找到离线清单，选 11 校验'; else echo '未找到完整离线清单'; fi
    if [[ -z $envdir || ! -f $repo_dir/environment.yml ]]; then
        echo '新机或安装不完整。新系统选 1，已备系统依赖可选 2 或 4。'
    elif [[ $left != yes || $right != yes ]]; then
        echo '环境已装，网页腕部内参不全。先选 8 检查，旧机数据可选 6 恢复，或选 9 标定。'
    else
        echo '已发现左右内参。建议先选 5 备份，更新选 2，日常选 9。文件有效性须在网页复核。'
    fi
}
menu() {
    local choice action
    while true; do
        show_status
        cat <<'MENU'
 1  新机安装与 SteamVR 引导      2  联网更新采集项目
 3  检查并按需重建环境          4  离线安装或重装
 5  备份标定                    6  恢复标定
 7  SteamVR 无头显配置          8  版本、设备和环境检查
 9  启动采集网页               10  制作 B 盘
11  校验 B 盘                  12  查看网页错误
13  标定迁移说明                0  退出
MENU
        read -r -p '选择编号：' choice || return 0
        case "$choice" in
            0) return 0;; 1) action=--new;; 2) action=--update;; 3) action=--repair;;
            4) action=--offline;; 5) action=--backup;; 6) action=--restore;;
            7) action=--steam;; 8) action=--diagnose;; 9) action=--web;;
            10) action=--pack;; 11) action=--verify;; 12) action=--error;;
            13) action=--paths;; *) echo '请选择菜单中的编号'; continue;;
        esac
        bash "$self" "$action" || echo '操作未完成，请查看上方提示'
        read -r -p '回车返回菜单，输入 q 退出：' choice || return 0
        if [[ $choice == q ]]; then return 0; fi
    done
}
save_yaml() {
    [[ -d $repo_dir ]] || die '未找到项目'
    cd "$repo_dir"
    backup=$(mktemp -d "$state/backup-$(date +%Y%m%d-%H%M%S).XXXXXX")
    echo "备份目录 $backup"
    for f in tmp/*.yaml tmp/*.yml tmp/{umi-web,intrinsics}/*.{yaml,yml} robot/calibration/*.{yaml,yml}; do
        [[ -f $f ]] || continue
        cp -L --parents -- "$f" "$backup/"
        echo "已备份 $f"
    done
    echo '重装系统前请将上述备份与采集数据另存到外部介质。'
}
restore_yaml() {
    echo '请选择同一套设备的备份根目录，必须含 tmp/。请先停止采集及网页。'
    find "$state" -mindepth 1 -maxdepth 1 -type d -name 'backup-*' | sort -r | head -n 10 || true
    read -r -p '输入旧项目或备份的绝对路径：' src
    [[ $src == /* && -d $src/tmp ]] || die '无效的备份路径'
    echo '仅恢复内参、夹爪宽度和设备绑定。跳过 vision.yaml 和仓库外参。'
    read -r -p '输入 y 只补缺失，输入 OVERWRITE 覆盖同名文件，其余取消：' answer
    [[ $answer == y || $answer == OVERWRITE ]] || die '已取消'
    save_yaml
    python3 - "$src" "$repo_dir" "$answer" <<'PY'
from pathlib import Path
import os,sys,tempfile
src,dst=map(Path,sys.argv[1:3])
roles=["gripper_left","gripper_right","recording_left","recording_right"]
extra=["tactile_alignment","camera_tracker_alignment","gripper_width"]
count=0
for folder,keys in [("umi-web",roles+extra),("intrinsics",roles)]:
    for key in keys:
        rel=Path("tmp")/folder/(key+".yaml")
        a,b=src/rel,dst/rel
        if not a.is_file() or a.is_symlink() or not a.stat().st_size: continue
        if a.resolve()!=src.resolve()/rel or b.resolve()!=dst.resolve()/rel or b.is_symlink():
            sys.exit("拒绝符号链接 "+str(rel))
        if b.exists() and sys.argv[3]!="OVERWRITE":
            print("跳过",rel)
            continue
        b.parent.mkdir(parents=True,exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=b.parent,delete=False) as temp:
            temp.write(a.read_bytes())
        os.replace(temp.name,b)
        count+=1
        print("恢复",rel)
print("写入文件数",count,"请在网页核对设备序列号、左右绑定和分辨率。")
PY
}
case "$mode" in
  -h|--help) echo 'bash bootstrap_new.sh [install|--update|--system|--pack|--offline|--verify|--rebuild|--paths|--check|--web|--error]
无参数打开交互菜单。--status 查看状态，--diagnose 检查设备与版本
--new 新机引导，--os-only 系统及 Steam，--steam 配置 SteamVR，--repair 检查后按需重建
--backup 备份，--restore 恢复。install 或 --update 更新内网默认分支并检查同名环境。更新前关闭网页和采集程序。
--system 额外安装 Ubuntu 26.04 系统组件及 Steam
--rebuild 用本地代码重建同名环境，替换前确认，保留旧环境
--pack 制作 B 盘，--verify 校验，--offline 离线安装或重装
--paths 迁移说明   --check 本地检查   --web 检查后启动   --error 查询运行中的服务'; exit 0;;
  --paths) paths; exit 0;;
  --menu|--new|--steam|--repair|--os-only|--status|--diagnose|--backup|--restore|install|--update|--system|--pack|--offline|--verify|--rebuild|--check|--web|--error) ;;
  *) die '请查看 --help';;
esac
(( $# <= 1 && EUID != 0 )) || die '请用普通用户执行，最多一个参数'
state="$HOME/.local/share/vive-calibration"
mkdir -p -m 700 "$state"
stage=准备
trap 'echo "操作未完成，失败阶段 $stage，脚本行号 $LINENO" >&2' ERR
if [[ $mode == --error ]]; then
    python3 -c '
import json,urllib.request
d=json.load(urllib.request.urlopen("http://127.0.0.1:8765/api/state",timeout=5))
for k in ("state","calibration_error","error","workspace"): print(k,d.get(k))'
    exit
fi
platform() { . /etc/os-release; echo "$ID-$VERSION_ID-$(uname -m)"; }
case "$mode" in
    --menu) menu; exit;;
    --status) show_status; exit;;
    --steam) steam_guide; exit;;
    --new)
        echo 'Ubuntu 26.04 新机。输入 1 联网安装全部，2 联网安装系统和 Steam 后从 B 盘还原应用。'
        read -r -p '输入 1 或 2，其他取消：' route
        case "$route" in
          1) bash "$self" --system;;
          2) bash "$self" --os-only; bash "$self" --offline;;
          *) die '取消安装';;
        esac
        steam_guide
        exit;;
    --diagnose)
        bash "$self" --status
        echo '视频设备及当前账号权限'
        for f in /dev/video*; do
            [[ -e $f ]] || { echo '未发现 /dev/video*'; break; }
            ls -l "$f"
            if [[ ! -r $f || ! -w $f ]]; then echo "当前用户缺少读写权限 $f"; fi
            if command -v fuser >/dev/null; then fuser -v "$f" || true; fi
        done
        exec bash "$self" --check;;
    --repair)
        if bash "$self" --check; then echo '检查通过，无需重装'; exit 0; fi
        read -r -p '检查没有通过。确认无其他部署或网页运行，输入 y 使用本地代码联网重建：' answer
        [[ $answer == y ]] || die '已取消'
        exec bash "$self" --rebuild;;
esac
exec 9>"$state/deploy.lock"
flock -n 9 || die '请先关闭本脚本启动的网页或等待安装结束'

case "$mode" in
  --backup) save_yaml; exit;;
  --restore) restore_yaml; exit;;
esac
kit="$media_dir/offline-packages"
export PIP_RETRIES=8 PIP_DEFAULT_TIMEOUT=120 CONDA_REMOTE_MAX_RETRIES=5
export PIP_CACHE_DIR="$HOME/.cache/vive-pip"

files=(conda/runtime.tar.gz git/project.bundle pip/versions.json checksums/platform checksums/commit)
download_installer() {
    if [[ ! -e $installer ]]; then
        curl --retry 5 -fSL -C - https://repo.anaconda.com/miniconda/Miniconda3-py314_26.9.4-1-Linux-x86_64.sh -o "$installer.part"
        printf '%s  %s\n' "$checksum" "$installer.part" | sha256sum --check
        mv "$installer.part" "$installer"
    fi
}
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
if [[ $mode == --system || $mode == --os-only ]]; then
source /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 26.04 && $(uname -m) == x86_64 ]] || die '系统安装仅支持 Ubuntu 26.04 x86_64'
stage='安装 Git、系统依赖和原生 Steam'
printf '%s\n' "$stage"
sudo apt-get update
sudo apt-get install -y git curl psmisc ca-certificates libgl1 libglib2.0-0t64 software-properties-common
if ! dpkg --print-foreign-architectures | grep -Fx i386 >/dev/null; then
    sudo dpkg --add-architecture i386
fi
sudo add-apt-repository -y --no-update multiverse
sudo apt-get update
sudo apt-get install -y steam-installer
dpkg-query -W steam-installer
if [[ $mode == --os-only ]]; then exit 0; fi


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
    if [[ $mode != --offline && ! -e $installer ]]; then
        installer="$state/Miniconda3-latest-Linux-x86_64.sh"
        download_installer
    fi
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
import sys,cv2,numpy as np,yaml,openvr,pupil_apriltags,scipy,av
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
for entry in yaml.safe_load(sys.argv[1])["dependencies"]:
    if isinstance(entry,dict):
        for line in entry["pip"]:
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
print("ChArUco 检测通过",len(ids))' "$(umi_spec)"
stage=网页入口检查
help_output=$(run_python data-collection/collect_dual_arm.py --help)
[[ $help_output == *--web* ]] || die '缺少 --web'
}

stamp="$state/$name.sha256"
case "$mode" in
--pack|--web|--check)
    cd "$repo_dir"
    expected=$(fingerprint_of)
    [[ -s $stamp && $(cat "$stamp") == "$expected" ]] || die '请先 --update 或 --rebuild'
    validate
    if [[ $mode == --web ]]; then
        echo "浏览器打开 http://127.0.0.1:8765。六相机工位选六相机触觉，核对左右绑定，再检查或标定腕部内参和夹爪宽度。"
        log=$(mktemp "$state/web.XXXXXXXX")
        echo "WebUI 日志 $log"
        run_python data-collection/collect_dual_arm.py --web --tactile 2>&1 | tee "$log"
    elif [[ $mode == --pack ]]; then
        stage=打包
        command -v conda-pack >/dev/null || die '请先安装 conda-pack'
        download_installer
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
save_yaml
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

umi_spec > "$backup/umi-environment.yml"
fingerprint=$(fingerprint_of)
stage=环境版本核对
cat "$backup/umi-environment.yml"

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
        "$conda_bin" env create -p "$prefix" -f "$backup/umi-environment.yml" -y
    fi
else
    echo '依赖清单未变，复用环境'
fi
validate
cd "$repo_dir"
if [[ -n ${preview:-} ]]; then git merge --ff-only "$target"; fi
changing=no
echo "$fingerprint" > "$stamp"
echo '检查通过。运行 bash bootstrap_new.sh --web'
