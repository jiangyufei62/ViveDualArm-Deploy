# ViveDualArm 采集机安装与更新指南

适用于 [bootstarp_new.sh](bootstarp_new.sh)。文件名中的 `bootstarp` 请按原样输入。系统安装、磁盘分区和 SteamVR 配置见[原装机指南](README.md)。

## 已装好采集机，今天怎么用？

在包含脚本的部署仓库目录中，以采集账号运行。只想启动网页时直接执行以下命令，无需手动激活 Conda。

```bash
bash bootstarp_new.sh --web
```

打开 [采集工作台](http://127.0.0.1:8765)。六相机工位请选择「六相机触觉」，先检查左右相机与 Tracker 绑定，再检查腕部内参和夹爪宽度。

### 更新代码

先结束采集，在启动网页的终端按 Ctrl+C。如果当前激活了 `vive-dual-arms`，先执行 `conda deactivate`。

```bash
# 在 ViveDualArm-Deploy 的 Git 工作区更新部署脚本
git pull --ff-only

# 更新 ~/ViveDualArm 内网采集代码，通过检查后再启动网页
bash bootstarp_new.sh --update && bash bootstarp_new.sh --web
```

如果从 U 盘或 ZIP 运行，先下载新版脚本，跳过第一条 Git 命令。脚本会拉取内网默认分支，只允许快进更新。遇到本地受跟踪文件有修改、提交分叉或分支不符时，先运行 `git -C ~/ViveDualArm status -sb` 核对，保留现场修改。

> **出现删除环境提示时**，输入完整的 `vive-dual-arms` 才会重建。直接回车会取消，采集代码此时可能已更新。检查通过后再开始采集。

## 首次部署

1. 连接公司内网，准备内网 Git 只读账号及下载依赖所需的网络。采集代码默认放在 `~/ViveDualArm`。
2. 如果没有 Conda，将原装机指南指定的 `Miniconda3-latest-Linux-x86_64.sh` 放在脚本旁边。脚本会校验安装包，校验失败时请核对文件版本。
3. Ubuntu 26.04 x86_64 新机执行下方命令。已有系统依赖和 Steam 的机器可直接用 `--update`。请用普通账号运行，系统安装步骤会单独调用 sudo。

```bash
bash bootstarp_new.sh --system
```

按原装机指南完成 SteamVR 配置，确认两只 Tracker 已连接，再执行 `bash bootstarp_new.sh --web`。软件自检不会打开真实相机，首次验收还需分别确认左右腕部画面能持续显示。

## 环境版本与重建

脚本使用同名 Conda 环境 `vive-dual-arms`。具体版本以当前采集代码为准。更新时比较 `environment.yml`、`requirements.txt` 和 `deployment/requirements*.txt` 的文件内容，首次接管旧环境或这些文件变化时提示重建。若没有同名环境则直接创建。

| 操作 | 在部署脚本目录执行 |
| --- | --- |
| 查看当前采集代码提交 | `git -C ~/ViveDualArm rev-parse HEAD` |
| 检查环境、ChArUco 检测、JPEG 编码和网页入口 | `bash bootstarp_new.sh --check` |
| 用本地采集代码重建环境，不拉取代码 | `bash bootstarp_new.sh --rebuild` |
| 查看备份迁移提示 | `bash bootstarp_new.sh --paths` |

检查包括 pip 依赖关系、Python 版本、主依赖文件中 NumPy、OpenCV、PyYAML 的版本要求及多个 OpenCV 包混装。文件指纹相同也会执行自检。

**重建前先确认能下载依赖。** 脚本会导出旧环境配置到备份目录的 `previous-environment.yml`，然后删除旧环境并重新安装。手工追加的包可能丢失，安装失败不会自动恢复。修复网络或依赖问题后可重新执行 `--rebuild`。早期脚本按路径创建的独立环境会保留。

## 标定文件放在哪里？

同机更新通常无需复制。更新已有项目或重建前，脚本将下列目录中的 YAML 文件备份到 `~/.local/share/vive-calibration/backup-日期时间.随机后缀/`，实际路径见终端。备份保留相对路径，不包含采样图像和采集数据。

| 用途 | 相对 ~/ViveDualArm 的路径 |
| --- | --- |
| 网页左右腕部内参 | `tmp/umi-web/gripper_left.yaml`、`tmp/umi-web/gripper_right.yaml` |
| 网页录制角色内参 | `tmp/umi-web/recording_left.yaml`、`tmp/umi-web/recording_right.yaml` |
| 夹爪宽度 | `tmp/umi-web/gripper_width.yaml` |
| 六相机触觉绑定 | `tmp/umi-web/tactile_alignment.yaml` |
| 双腕相机绑定 | `tmp/umi-web/camera_tracker_alignment.yaml` |
| 命令行标定的默认内参 | `tmp/intrinsics/` |
| 项目根目录下 tmp 中的其他标定 | `tmp/*.yaml`、`tmp/*.yml` |
| 相机及 Tracker 到 TCP 的外参 | `robot/calibration/` |

### 从旧电脑迁移左右腕部内参

确认相机、镜头、左右位置和采集分辨率一致。停止网页，把下方 OLD 改成包含 `tmp/` 的旧项目或备份根目录。若曾用命令行标定，将来源目录改为 `$OLD/tmp/intrinsics`。

```bash
OLD="/实际路径/旧项目或备份根目录"
SRC="$OLD/tmp/umi-web"
DST="$HOME/ViveDualArm/tmp/umi-web"
mkdir -p "$DST"
cp -nv "$SRC"/gripper_{left,right}.yaml "$DST/"
ls -lh "$DST"/gripper_{left,right}.yaml
```

已有同名文件会跳过。换机后重新核对 USB 路径与 Tracker 序列号。让网页重新生成 `vision.yaml`，避免带入旧绝对路径。夹爪宽度与外参需要核对安装位置和设备配置后再复用。

## 点击标定后画面自动关闭

首次使用时，左右内参显示「待配置」并提示文件不存在，可以直接开始标定。不要创建空 YAML。若画面打开后退出，保持网页服务运行，在另一个终端进入脚本目录执行：

```bash
bash bootstarp_new.sh --error
```

记录 `calibration_error`。若服务已退出，查看启动时打印的 `~/.local/share/vive-calibration/web.*` 日志，搜索 `UMI calibration failed` 和后面的异常。若提示设备忙，可用 `fuser -v /dev/video*` 查看占用进程，确认后关闭对应程序。反馈问题时附上采集代码提交号、采集模式和异常末尾几行。
