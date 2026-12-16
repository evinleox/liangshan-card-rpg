"""Run Godot against a private loopback Go process with disposable test data."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def prepare_shop(config):
    # Buy deterministic materials through the normal protocol, without altering the server checkout.
    path = config / "shop.json"
    goods = json.loads(path.read_text(encoding="utf-8-sig"))
    rewards = [("gold", 0, 120000), ("fragment", 201003, 430), ("fragment", 301003, 30)]
    rewards += [("equip", n, 1) for n in (3011, 3012, 3013, 3014, 3015, 3016, 3037, 3038, 3039)]
    for i, (kind, item, count) in enumerate(rewards, start=9100):
        goods.append(dict(id=i, currency="diamond", price=1, limit_type="lifetime", limit=1,
                          reward=dict(kind=kind, id=item, count=count)))
    path.write_text(json.dumps(goods, ensure_ascii=False), encoding="utf-8")


def launch(godot, server, tmp):
    subprocess.run([sys.executable, str(ROOT / "tools/sync_protocol.py"), "--check",
                    "--proto-dir", str(server / "api/proto")], check=True)
    config = tmp / "configs"
    shutil.copytree(server / "configs", config)
    prepare_shop(config)
    exe = tmp / "allinone.exe"
    subprocess.run(["go", "build", "-o", str(exe), "./cmd/allinone"], cwd=server, check=True)
    secret = secrets.token_hex(32)
    address = "127.0.0.1:0"
    args = [str(exe), "-config", str(config), "-http", address, "-tcp", address, "-ws", address]
    log = tmp / "server.log"
    with log.open("wb") as output:
        process = subprocess.Popen(args, cwd=tmp, stdout=output, stderr=output,
                                   env=dict(os.environ, ADMIN_TOKEN=secret))
        try:
            for _ in range(150):
                match = re.search(rb"Login (http://127\.0\.0\.1:\d+)/api/v1/login", log.read_bytes())
                if match:
                    break
                if process.poll() is not None:
                    raise SystemExit("Go startup failed: " + log.read_text(errors="replace")[:600])
                time.sleep(0.1)
            else:
                raise SystemExit("Go startup timeout")
            url = match[1].decode()
            print("Testing isolated allinone", url, flush=True)
            result = subprocess.run([godot, "--headless", "--path", str(ROOT), "--script",
                                     "res://tests/run_tests.gd", "--", "--f4-local", url],
                                    env=dict(os.environ, F5_LOCAL_ADMIN=secret, CARD_ASSET_MANIFEST=""),
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=150)
            print(result.stdout.decode("utf-8", errors="replace"))
            if result.returncode or b"ERROR:" in result.stdout or b"F5 live: OK" not in result.stdout or b"0 failures" not in result.stdout:
                raise SystemExit("Live checks failed")
        finally:
            if process.poll() is None:
                process.terminate()
            process.wait(timeout=10)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--server", type=Path, default=ROOT.parent / "card-game-server")
    options = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="liangshan-f5-") as directory:
        launch(options.godot, options.server.resolve(), Path(directory))
