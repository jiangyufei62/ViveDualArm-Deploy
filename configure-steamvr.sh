#!/usr/bin/env bash
set -euo pipefail

case ${1:-} in
    --help|-h)
        printf '用法：bash configure-steamvr.sh [SteamVR 实际安装目录]\n'
        exit 0
        ;;
esac
if [[ $# -gt 1 || $EUID == 0 ]]; then
    printf '请以采集用户运行。用法：bash configure-steamvr.sh [SteamVR 实际安装目录]\n' >&2
    exit 1
fi
if pgrep -u "$UID" -x 'vrserver|vrmonitor|vrcompositor' >/dev/null; then
    printf '请先退出 SteamVR，再运行此脚本。\n' >&2
    exit 1
fi

python3 - "${1:-$HOME/.steam/steam/steamapps/common/SteamVR}" <<'PY'
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
from datetime import datetime


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"配置重复键：{key}")
        result[key] = value
    return result


def stage_file(path, content):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
            shutil.copymode(path, temporary)
        except BaseException:
            temporary.unlink(missing_ok=True)
            raise
    return temporary


root = Path(sys.argv[1]).expanduser().resolve()
targets = (
    (
        root / "resources/settings/default.vrsettings",
        "steamvr",
        {
            "requireHmd": False,
            "forcedDriver": "null",
            "activateMultipleDrivers": True,
            "enableHomeApp": False,
        },
    ),
    (
        root / "drivers/null/resources/settings/default.vrsettings",
        "driver_null",
        {"enable": True},
    ),
)
stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
staged = []
applied = []
try:
    # 核对两份文件并准备好备份，再替换任一文件。
    for path, section, settings in targets:
        path = path.resolve(strict=True)
        old = path.read_bytes()
        data = json.loads(old, object_pairs_hook=unique_object)
        if not isinstance(data, dict) or not isinstance(data.get(section), dict):
            raise ValueError(f"{path} 缺少配置段 {section}")
        missing = settings.keys() - data[section].keys()
        if missing:
            raise ValueError(f"{path} 缺少预期字段 {', '.join(sorted(missing))}")
        if all(type(data[section][key]) is type(value) and data[section][key] == value
               for key, value in settings.items()):
            print(f"配置已符合基线：{path}")
            continue
        data[section].update(settings)
        new = (json.dumps(data, ensure_ascii=False, indent=4) + "\n").encode("utf-8")
        backup = path.with_name(f"{path.name}.bak-{stamp}")
        shutil.copy2(path, backup)
        staged.append((path, stage_file(path, new), backup, old, section, settings))
        print(f"已备份：{backup}")

    for path, temporary, backup, old, section, settings in staged:
        if path.read_bytes() != old:
            raise ValueError(f"配置在准备期间发生变化：{path}")
    for path, temporary, backup, old, section, settings in staged:
        os.replace(temporary, path)
        applied.append((path, backup))
        current = json.loads(path.read_bytes(), object_pairs_hook=unique_object)
        if any(current[section][key] != value for key, value in settings.items()):
            raise ValueError(f"回读检查失败：{path}")
        print(f"已配置：{path}")
except BaseException as error:
    print(f"配置失败：{error}", file=sys.stderr)
    for path, backup in reversed(applied):
        try:
            os.replace(stage_file(path, backup.read_bytes()), path)
            print(f"已从备份恢复：{path}", file=sys.stderr)
        except OSError as restore_error:
            print(f"恢复失败：{restore_error}，请使用 {backup} 手工恢复。", file=sys.stderr)
    sys.exit(1)
finally:
    for _, temporary, *_ in staged:
        temporary.unlink(missing_ok=True)

manifest = root.parent.parent / "appmanifest_250820.acf"
if manifest.is_file():
    build = re.search(r'"buildid"\s+"([^"]+)"', manifest.read_text(errors="replace"))
    if build:
        print(f"SteamVR build ID：{build[1]}")
print("请重启 SteamVR，确认两只 Tracker 在无头显下有有效位姿，并完成网页试录。")
PY
