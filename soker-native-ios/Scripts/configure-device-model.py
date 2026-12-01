#!/usr/bin/env python3
"""Provision the locally configured model for cold launches on a development iPhone."""
import argparse
import json
import os
import plistlib
import subprocess
from pathlib import Path
from urllib.parse import urlsplit


def main():
    parser = argparse.ArgumentParser(description="把本机模型配置保存到已安装 Soker 的开发 iPhone。")
    parser.add_argument("device", nargs="?", help="有多台设备时填写设备名或标识。")
    parser.add_argument("--bundle-id", default="org.soker.native")
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1] / "Secrets.plist"
    try:
        with source.open("rb") as file:
            settings = plistlib.load(file)
        values = {key: settings[key].strip() for key in ("APIKey", "BaseURL", "Model")}
        endpoint = urlsplit(values["BaseURL"])
        if (not all(values.values()) or endpoint.scheme != "https" or not endpoint.hostname
                or endpoint.username or endpoint.password or endpoint.query or endpoint.fragment):
            raise ValueError
    except (OSError, AttributeError, KeyError, ValueError, plistlib.InvalidFileException):
        raise SystemExit(f"请先在 {source} 填写 APIKey、HTTPS BaseURL 和 Model。")

    env = os.environ.copy()
    xcode = Path("/Applications/Xcode.app/Contents/Developer")
    if xcode.is_dir():
        env.setdefault("DEVELOPER_DIR", str(xcode))
    device = args.device
    if not device:
        result = subprocess.run(["xcrun", "xcdevice", "list", "--timeout", "5"], env=env,
                                stdout=subprocess.PIPE, text=True, check=True)
        phones = [d for d in json.loads(result.stdout) if d.get("available") and not d.get("simulator")
                  and d.get("platform", "").endswith("iphoneos")]
        if len(phones) != 1:
            raise SystemExit("请连接并解锁一部 iPhone；连接多台时，把设备名作为脚本参数。")
        device = phones[0]["identifier"]

    # devicectl passes these to the launched app. Keep credentials out of argv, build products and stdout.
    for name, field in [("API_KEY", "APIKey"), ("BASE_URL", "BaseURL"), ("MODEL", "Model")]:
        env["DEVICECTL_CHILD_LLM_" + name] = values[field]
    result = subprocess.run(["xcrun", "devicectl", "device", "process", "launch", "--device", device,
                             "--terminate-existing", "--timeout", "45", args.bundle_id], env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if result.returncode:
        raise SystemExit("Soker 未能启动。请确认手机已解锁，且已用 Xcode 安装并信任当前版本，再运行一次。")
    print("已启动 Soker 并传入模型配置。手机会将配置保存在本机钥匙串，换 Key 时再运行此脚本。")


if __name__ == "__main__":
    main()
