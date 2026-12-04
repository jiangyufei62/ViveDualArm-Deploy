#!/usr/bin/env bash
set -Eeuo pipefail

media_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_url='http://192.168.110.161:3000/Lweb/ViveDualArm.git'
commit='f3a3e3ed52265f136dea283b6e851608b1d71f58'
repo_dir="$HOME/ViveDualArm"
conda_prefix="$HOME/miniconda3"
installer="$media_dir/Miniconda3-latest-Linux-x86_64.sh"
checksum='76cf791877078e74410f64e5c2ef7da4e217fd7a433c2c3674c9d9695225c3bb'
env_name='vive-dual-arms'

die() { printf '错误：%s\n' "$*" >&2; exit 1; }
stage='检查部署条件'
clone_stage=''
cleanup() {
    if [[ -n $clone_stage ]]; then
        rm -rf -- "$clone_stage"
    fi
}
trap cleanup EXIT
trap 'printf "部署失败：%s（第 %s 行）\n" "$stage" "$LINENO" >&2' ERR

if [[ ${1:-} == --help ]]; then
    printf '用法：bash bootstrap.sh\n用 Ubuntu 桌面采集账号运行，脚本在安装系统包时调用 sudo。\n'
    exit 0
fi
[[ $# == 0 ]] || die '运行 bash bootstrap.sh --help 查看用法。'
[[ $EUID != 0 ]] || die '请使用日常采集账号运行。'
source /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 26.04 && $(uname -m) == x86_64 ]] ||
    die '需要 Ubuntu 26.04 LTS x86_64。'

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

stage='拉取并核对固定代码版本'
printf '%s\n' "$stage"
if [[ ! -e $repo_dir && ! -L $repo_dir ]]; then
    clone_stage=$(mktemp -d "$HOME/.ViveDualArm-clone.XXXXXX")
    printf '请在 Git 提示时输入公司发放的仓库凭据。\n'
    git -c credential.helper= clone -- "$repo_url" "$clone_stage/repo"
    git -C "$clone_stage/repo" checkout --detach "$commit"
    mv -T --no-clobber -- "$clone_stage/repo" "$repo_dir"
    [[ ! -e $clone_stage/repo ]] || die '目标目录已出现，请核对后重跑。'
fi
[[ $(git -C "$repo_dir" rev-parse --show-toplevel) == "$(realpath "$repo_dir")" ]] ||
    die "$repo_dir 不是独立的 Git 工作区。"
[[ $(git -C "$repo_dir" remote get-url origin) == "$repo_url" ]] ||
    die '现有仓库的 origin 与部署地址不同，请核对。'
[[ $(git -C "$repo_dir" rev-parse HEAD) == "$commit" ]] ||
    die "现有仓库的提交与部署基线不同，请先核对 $repo_dir。"
[[ -z $(git -C "$repo_dir" status --porcelain --untracked-files=no) ]] ||
    die '现有仓库有受 Git 跟踪的改动，请先核对。'
cd -- "$repo_dir"
[[ -f environment.yml ]] || die '缺少 environment.yml。'

stage='安装或复用 Miniconda'
if [[ -z $conda_bin ]]; then
    bash "$installer" -b -p "$conda_prefix"
    conda_bin="$conda_prefix/bin/conda"
fi

stage='创建或检查 Conda 环境'
if ! "$conda_bin" run -n "$env_name" python --version >/dev/null 2>&1; then
    "$conda_bin" env create -n "$env_name" -f environment.yml
fi
"$conda_bin" run -n "$env_name" python -m pip check
help_output=$("$conda_bin" run -n "$env_name" python data-collection/collect_dual_arm.py --help)
grep -F -- '--web' <<<"$help_output" >/dev/null || die '采集入口没有 --web 参数。'

printf '部署提交：%s\n项目目录：%s\nConda：%s\n' "$commit" "$repo_dir" "$conda_bin"
printf '下一步：登录 Steam，安装并首次启动 SteamVR，退出 SteamVR 后运行 configure-steamvr.sh。\n'
printf '启动网页：进入项目目录后运行 %q run --no-capture-output -n %q python data-collection/collect_dual_arm.py --web\n' "$conda_bin" "$env_name"
