# 六相机手持 UMI 采集机部署指南

本分支默认使用六相机触觉模式（两路腕部、四路触觉、两只 Tracker）。联网安装只创建采集环境，保留环境名 `vive-dual-arms`。不下载 pyAgxArm、Pinocchio、CasADi、Torch 等机械臂或推理依赖。此配置不覆盖实体机械臂、深度相机 SDK、训练或模型部署。

**旧版安装失败后重试**：关闭采集程序，若已激活项目环境请先退出。在已检出 guided-deploy 的部署仓库中执行以下命令。使用 U 盘时请更新整个部署目录并跳过 git pull。

```bash
git pull --ff-only
bash bootstrap_new.sh --rebuild
bash bootstrap_new.sh --web
```

首次切换轻量版会提示替换旧环境，核对后输入 `vive-dual-arms`。只想使用现有内网代码时选重建，需同步内网代码时用 `--update`。旧版 B 盘中的完整环境不会自动精简，应在新版验收通过后重新制作离线包。

从 `guided-deploy` 分支获取脚本。已有 B 盘的工位直接在部署文件目录运行最后一行。请用采集账号操作，安装系统组件时才会单独调用 sudo。

```bash
git clone --single-branch -b guided-deploy https://github.com/jiangyufei62/ViveDualArm-Deploy.git
cd ViveDualArm-Deploy
bash bootstrap_new.sh
```

只打开菜单不会安装、更新或重建。首页检查标准 Conda 环境及网页默认的左右夹爪内参文件。已找到文件仅说明它非空，仍需在网页确认设备绑定、图像尺寸和标定有效性。命令行内参或录制角色请看菜单 13。

## 三种工位怎么选

### A. 全新电脑或重装了 Ubuntu

1. 选 **1**。Ubuntu 26.04 x86_64 可选路线 1 全程联网安装，或路线 2 联网安装系统组件和 Steam，再用已制作的 B 盘安装采集应用。已有系统镜像、Git、运行库及 Steam 的离线工位可直接选 **11 → 4**。
2. 打开 Steam 完成首次更新，登录后搜索并安装 SteamVR。首次启动完成初始化，再完全退出 SteamVR。菜单 1 会在终端等待，也可稍后选 **7**。默认库按回车，其他库输入 SteamVR 实际安装目录。确认后输入 y，脚本备份、配置并复核无头显设置。
3. 重启 SteamVR，打开基站、核对频道、接入接收器，逐只配对 Tracker。核对左右 LHR 序列号和有效位姿。固定相机 USB 插口，关闭其他相机预览。保持 SteamVR 运行。
4. 若重装的是原工位，先选 **6** 恢复该工位的外部备份。选 **8 → 9** 复核设备并试录。全新夹具按 B 的标定顺序操作。

### B. 已安装环境，左右内参缺失或只有一侧

先选 **8**。第一次接管旧环境、缺少验收记录或依赖已变化时，关闭采集和网页，退出项目 Conda 环境，再选 **2**。如检查通过可直接使用。SteamVR 已配置则只需启动并确认追踪。选 **9** 打开 [网页](http://127.0.0.1:8765)，选择实际采集模式，六相机工位按下列顺序操作。

1. 分配相机角色并保存左右 Tracker 对齐。
2. 分别标定缺失的腕部内参，采集多个不同角度的清晰 ChArUco 视角，求解并保存。
3. 完成夹爪宽度标定，检查两侧相机和 Tracker 到 TCP 的状态。
4. 试录左右平移、转动、开合并回读视频、位姿和净宽。

### C. 已安装环境，已有标定

日常启动 SteamVR 后选 **9**。更新时先正常结束采集，Ctrl+C 关闭网页，选 **5 → 2 → 8 → 9**。仅业务代码变更时复用原环境。首次接管或依赖变化需要确认替换。重新核对左右绑定和画面后试录，无需仅因代码更新重复标定。

## 菜单速查

| 编号 | 命令参数 | 用途 |
|---|---|---|
| 1 | `--new` | 新机安装及 SteamVR 引导 |
| 2 | `--update` | 更新内网应用，检查环境 |
| 3 | `--repair` | 检查通过则退出，失败后可确认使用本地代码联网重建整个环境 |
| 4 | `--offline` | 校验并从 B 盘恢复应用，重复执行会替换环境 |
| 5 / 6 | `--backup` / `--restore` | 本机备份或从同一工位备份恢复 |
| 7 | `--steam` | 配置无头显运行。SteamVR 更新后若设置丢失可重做 |
| 8 | `--diagnose` | 查看版本、远端提交、视频节点、权限、占用及软件自检 |
| 9 | `--web` | 启动采集网页 |
| 10 / 11 | `--pack` / `--verify` | 制作或校验 B 盘 |
| 12 / 13 | `--error` / `--paths` | 在另一个终端读取网页错误或查看标定路径 |
| 0 | | 退出 |

自定义 SteamVR 库可用 `STEAMVR_DIR="/实际路径/SteamVR" bash bootstrap_new.sh`。检查能识别 vrserver 进程和配置，不能代替硬件追踪验收。远端查询超时或需要凭据时显示未知。

恢复时输入包含 `tmp/` 的旧项目或备份根目录绝对路径。输入 y 仅补缺失，输入 OVERWRITE 覆盖同名文件，写入前自动再备份当前配置。仅恢复默认内参、绑定和宽度 YAML，跳过 vision.yaml 和仓库外参。备份在本机，重装系统前务必另存到外部介质。

## B 盘及命令行参考


| 采集机情况 | 操作 |
| --- | --- |
| 全新 Ubuntu 或重装了操作系统 | 先准备系统依赖、Steam 和 SteamVR，联网可用 `--system`，已有系统镜像可直接离线恢复应用 |
| 已有系统依赖，未安装采集项目 | 联网用 `--update`，使用完整 B 盘用 `--offline` |
| 代码和环境都在，只想更新 | 用 `--update`，依赖未变时复用同名环境 |
| 环境不完整，想保留本地代码 | 用 `--rebuild` 联网重建 |
| 已有环境，准备按 B 盘版本重装 | 用 `--verify` 后执行 `--offline`，需要确认替换，代码只允许快进 |

**重装操作系统之前**，将本机标定 YAML、现场改过的外参和采集数据按工位另存到外部介质并检查可读性。系统盘格式化后无法靠同盘备份恢复。不要把制作机的标定参数批量分发给不同设备。

## 在一台已验收的采集机上制作 B 盘

```bash
git clone -b guided-deploy --single-branch https://github.com/jiangyufei62/ViveDualArm-Deploy.git
cd ViveDualArm-Deploy
bash bootstrap_new.sh --check
```

若没有环境指纹，先执行 `bash bootstrap_new.sh --update` 完成接管，再实测左右相机。制作机需要 curl、Git 和 PATH 中的 conda-pack。可将打包工具单独安装到工具环境。下面命令需要已能调用 conda。

```bash
conda create -y -n vive-pack-tools -c conda-forge --override-channels conda-pack
conda run --no-capture-output -n vive-pack-tools bash bootstrap_new.sh --pack
bash bootstrap_new.sh --verify
```

使用干净、可信的标准 Conda 安装，项目环境应在其 `envs/vive-dual-arms`。打包会下载经过固定 SHA-256 校验的 Miniconda 安装器，已有该文件时直接校验。打包完成后把以下文件和目录**直接复制**到支持超过 4 GB 单文件的 B 盘。Git 克隆或下载 ZIP 只包含脚本与目录骨架。

```text
bootstrap_new.sh
README_new.md
Miniconda3-latest-Linux-x86_64.sh
configure-steamvr.sh
offline-packages/
├── conda/runtime.tar.gz
├── pip/versions.json
├── git/project.bundle
└── checksums/{platform,commit,SHA256SUMS}
```

Python 包已打入完整环境，pip 目录保存版本清单。Git 包含内网提交历史，环境也可能带有本机配置。只在授权工位之间传递，勿上传 GitHub。校验和用于发现传输损坏，请使用可信介质。制作新版时使用新目录，保留上一套验收通过的介质。

## 在目标机离线安装或重装

目标机应有同版本同架构的系统、兼容的硬件驱动、Git、Python 3、flock 和图形库。APT、Steam、SteamVR 及驱动不在应用离线包内。先停止采集和网页，退出已激活的项目环境，检查磁盘能同时容纳新旧环境。在 B 盘目录执行：

```bash
bash bootstrap_new.sh --verify && bash bootstrap_new.sh --offline
bash bootstrap_new.sh --check && bash bootstrap_new.sh --web
```

校验失败请从可信制作机重新复制。若目标机提交更新或历史已分叉，脚本停止，避免降级。离线新装使用固定提交，后续可联网执行 `--update`。重复执行 `--offline` 会重装，日常启动只用 `--web`。

适用于 [bootstrap_new.sh](bootstrap_new.sh)。系统安装、磁盘分区和 SteamVR 配置见[原装机指南](README.md)。

## 已装好采集机，今天怎么用？

在包含脚本的部署仓库目录中，以采集账号运行。只想启动网页时直接执行以下命令，无需手动激活 Conda。

```bash
bash bootstrap_new.sh --web
```

打开 [采集工作台](http://127.0.0.1:8765)。六相机工位请选择「六相机触觉」，先检查左右相机与 Tracker 绑定，再检查腕部内参和夹爪宽度。

### 更新代码

先结束采集，在启动网页的终端按 Ctrl+C。如果当前激活了 `vive-dual-arms`，先执行 `conda deactivate`。

```bash
# 在 ViveDualArm-Deploy 的 Git 工作区更新部署脚本
git pull --ff-only

# 更新 ~/ViveDualArm 内网采集代码，通过检查后再启动网页
bash bootstrap_new.sh --update && bash bootstrap_new.sh --web
```

如果从 U 盘或 ZIP 运行，先下载新版脚本，跳过第一条 Git 命令。脚本会拉取内网默认分支，只允许快进更新。遇到本地受跟踪文件有修改、提交分叉或分支不符时，先运行 `git -C ~/ViveDualArm status -sb` 核对，保留现场修改。

> **出现替换环境提示时**，输入完整的 `vive-dual-arms` 才会重建。直接回车会取消。检查通过后再开始采集。

## 首次部署

1. 连接公司内网，准备内网 Git 只读账号及下载依赖所需的网络。采集代码默认放在 `~/ViveDualArm`。
2. 如果没有 Conda，联网安装会自动下载固定版本，也可将原装机指南指定的 `Miniconda3-latest-Linux-x86_64.sh` 放在脚本旁边。脚本会校验安装包，校验失败时请核对文件版本。
3. Ubuntu 26.04 x86_64 新机执行下方命令。已有系统依赖和 Steam 的机器可直接用 `--update`。请用普通账号运行，系统安装步骤会单独调用 sudo。

```bash
bash bootstrap_new.sh --system
```

按原装机指南完成 SteamVR 配置，确认两只 Tracker 已连接，再执行 `bash bootstrap_new.sh --web`。软件自检不会打开真实相机，首次验收还需分别确认左右腕部画面能持续显示。

## 环境版本与重建

脚本使用同名 Conda 环境 `vive-dual-arms`。具体版本以当前采集代码为准。脚本从 `environment.yml` 提取 Python、pip 版本，从 `requirements.txt` 读取 NumPy、OpenCV、PyYAML、OpenVR、pupil-apriltags，从 `deployment/requirements-robot.txt` 只提取 SciPy，另加 PyAV 12.3.0 和 packaging。生成的 `umi-environment.yml` 保存在本次备份目录，原项目不变。更新时只比较采集清单指纹，首次接管旧环境或这些文件变化时提示重建。若没有同名环境则直接创建。

| 操作 | 在部署脚本目录执行 |
| --- | --- |
| 查看当前采集代码提交 | `git -C ~/ViveDualArm rev-parse HEAD` |
| 检查环境、ChArUco 检测、JPEG 编码和网页入口 | `bash bootstrap_new.sh --check` |
| 用本地采集代码重建环境，不拉取代码 | `bash bootstrap_new.sh --rebuild` |
| 查看备份迁移提示 | `bash bootstrap_new.sh --paths` |

检查包括 pip 依赖关系、Python 版本、主依赖文件中 NumPy、OpenCV、PyYAML 的版本要求及多个 OpenCV 包混装。文件指纹相同也会执行自检。

**重装保护**：旧环境移至 Conda 的 `envs/.vive-save.随机后缀/previous`，安装或自检正常报错退出时尝试放回原路径。成功后保留备份，按需人工清理。移动后的备份不能直接运行。断电或强制杀进程时可能需手工恢复，请先核对日志和原路径。系统包、驱动和 Steam 配置不随环境回退。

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
bash bootstrap_new.sh --error
```

记录 `calibration_error`。若服务已退出，查看启动时打印的 `~/.local/share/vive-calibration/web.*` 日志，搜索 `UMI calibration failed` 和后面的异常。若提示设备忙，可用 `fuser -v /dev/video*` 查看占用进程，确认后关闭对应程序。反馈问题时附上采集代码提交号、采集模式和异常末尾几行。
