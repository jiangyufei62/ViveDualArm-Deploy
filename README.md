# ViveDualArm 装机 SOP

本仓库提供 B 盘部署文件。目标机为已有 Windows 的 x86_64 电脑，Ubuntu 版本为 26.04.1 LTS。采集代码固定到内网仓库提交 `f3a3e3ed52265f136dea283b6e851608b1d71f58`。

## 1. 准备 A 盘和 B 盘

- **A 盘用来装 Ubuntu。** 在 Windows 用 Rufus 选择 Ubuntu 26.04.1 LTS Desktop amd64 ISO 和指定 U 盘，按 UEFI/GPT 制作。写入会清空选中的 U 盘。完成后贴上「A：Ubuntu 安装盘」。同一 A 盘可反复使用，换镜像或介质损坏才需重做。
- **B 盘用来部署 ViveDualArm。** 下载本仓库，把 `bootstrap.sh`、`configure-steamvr.sh`、本 SOP 和 `验收单.md` 放到同一目录。另将已校验的 `Miniconda3-latest-Linux-x86_64.sh` 放到该目录。安装包应使用同一份原始文件。脚本校验 SHA-256 `76cf791877078e74410f64e5c2ef7da4e217fd7a433c2c3674c9d9695225c3bb`。
- 准备可使用 sudo 的采集账号、公司 Wi-Fi、Git 读取凭据和 Steam 登录方式。Git 和 Steam 凭据由现场人员交互输入。内网仓库目前使用 HTTP。部署账号宜使用只读权限。
- 给基站标 A/B，给 Tracker、接收器、相机及固定 USB 插口标 L/R。整套旧夹具换机时，带上相应标定文件。

## 2. 在 Windows 中划出 400 GB

1. 备份资料。启用了 BitLocker 或设备加密时，先确认能获取本机恢复密钥。
2. 按 `Win + R` 输入 `msinfo32`，确认 BIOS 模式为 UEFI。
3. 按 `Win + R` 输入 `diskmgmt.msc`，打开磁盘管理。确认 D 盘所在的物理磁盘、容量和分区位置，拍照留存。
4. 右键 D 盘，选择「压缩卷」。确认可用压缩空间至少为 **409600 MB**，在「输入压缩空间量（MB）」输入 **409600**，点击压缩。
5. 确认出现约 400 GB 的**未分配空间**，D 盘仍可访问。保留这段未分配空间供 Ubuntu 使用。容量不足或盘符、磁盘布局不符时，停下来核对。独立 Linux SSD 工位跳过 D 盘压缩，核对专用盘型号和容量。

## 3. 安装 Ubuntu 双系统

1. 插 A 盘并重启，在启动菜单选择 UEFI USB 启动项。
2. 进入 Ubuntu 安装器，选择语言和键盘，连接公司 Wi-Fi。共盘部署选择与 Windows 共存的安装方式，核对预留磁盘空间。独立 SSD 部署确认安装目标为已确认可清空的专用盘。
3. 确认摘要中的目标磁盘和 Windows 分区。识别不到 Windows 或预留空间时停在确认页，由负责人核对。
4. 创建日常采集用户。安装结束后按提示拔 A 盘，分别启动 Windows 和 Ubuntu，确认 Windows D 盘仍可访问。Ubuntu 终端中可用 `cat /etc/os-release` 和 `uname -m` 核对系统及架构。

## 4. 执行 B 盘部署

插 B 盘，在「文件」中打开脚本目录，在该目录打开终端。用日常采集账号运行：

```bash
bash bootstrap.sh
```

脚本通过 APT 安装 Git、系统依赖和原生 Steam。Git 提示时输入内网仓库凭据。脚本将采集仓库检出到 `~/ViveDualArm`，校验并安装 U 盘中的 Miniconda（已有 Conda 时复用），创建或检查 `vive-dual-arms` 环境，并检查 `pip check` 和网页入口。仅在安装系统包时使用 sudo。

如果提示现有代码不符，先用 `git -C ~/ViveDualArm status --short`、`git -C ~/ViveDualArm rev-parse HEAD` 和 `git -C ~/ViveDualArm remote -v` 核对。环境创建中断后若留下可启动但不完整的环境，可在仓库根目录用对应 Conda 执行 `conda env update -n vive-dual-arms -f environment.yml` 后重跑脚本。APT、内网 Git 和 Conda/Pip 分别依赖相应的网络和软件源。

## 5. 登录 Steam 并配置 SteamVR

1. 从 Ubuntu 应用菜单打开 Steam，登录并安装 SteamVR。
2. 首次启动 SteamVR，完成初始化，再退出。默认安装目录为 `~/.steam/steam/steamapps/common/SteamVR`。自定义库通过「SteamVR → 属性 → 已安装文件 → 浏览」查找。
3. 在 B 盘脚本目录运行：

   ```bash
   bash configure-steamvr.sh
   # 自定义库时使用：
   # bash configure-steamvr.sh "/实际目录/steamapps/common/SteamVR"
   ```

   脚本备份并修改 `resources/settings/default.vrsettings` 中的 `steamvr` 段，将 `requireHmd` 设为 `false`、`forcedDriver` 设为字符串 `"null"`、`activateMultipleDrivers` 设为 `true`、`enableHomeApp` 设为 `false`。同时把 `drivers/null/resources/settings/default.vrsettings` 的 `driver_null.enable` 设为 `true`。其余配置值保留，修改的 JSON 文件会重新缩进。全局 `driver_defaults.vrsettings` 沿用 SteamVR 自带配置。
4. 记录输出中的 build ID，重启 SteamVR。脚本遇到非标准 JSON、重复键或意外的文件结构会退出，现场可核对 SteamVR 版本与配置。若需回退，退出 SteamVR，再用脚本打印的对应备份恢复文件。

旧样机验收附件的 `forcedDriver` 是空字符串。此部署版按最新要求使用 `"null"`，以首台新机双 Tracker 实测和试录签收为准。

## 6. 接入设备并进行网页试录

1. 上电基站 A/B。在 SteamVR 中现场调试并登记实际 channel，同一覆盖区域内核对冲突。
2. 插入接收器，逐只配对 Tracker，登记左右 `LHR-...`。相机接入固定 L/R USB 插口，关闭可能占用相机的预览程序。
3. 在采集用户会话中保持 SteamVR 运行，并在终端启动网页：

   ```bash
   source "$HOME/miniconda3/etc/profile.d/conda.sh"
   conda activate vive-dual-arms
   cd "$HOME/ViveDualArm"
   python data-collection/collect_dual_arm.py --web
   ```

   复用其他 Conda 安装时，使用部署脚本打印的 Conda 路径和网页启动命令。
4. 打开终端显示的网页地址。依次遮住左、右镜头确认画面；保持一手静止，逐侧移动 Tracker 确认左右配对。按网页提示完成或导入鱼眼内参、夹爪净宽和夹具安装标定。
5. 重启 Ubuntu，再启动 SteamVR 和网页，确认两路相机、两只 Tracker 和标定可用。在独立测试目录录一条短样本，左右分别做平移、转动和开合，保存并回读。核对视频、位姿和净宽后填写验收单。
