"""Build a Godot asset override manifest using only the Python standard library."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import time
from urllib.parse import quote


def build(root: Path, base_url: str, version: int) -> dict:
    overrides = {}
    for path in sorted(root.rglob("*")):
        if not path.is_file() or path.suffix.lower() not in {".png", ".jpg", ".jpeg", ".webp", ".csv"}:
            continue
        if not path.resolve().is_relative_to(root):
            raise ValueError(f"Outside override directory: {path}")
        key = path.stem
        if (path.suffix.lower() == ".csv") != (key in {"ui", "content"}):
            raise ValueError(f"CSV overrides must be ui.csv or content.csv: {path}")
        if not re.fullmatch(r"[A-Za-z0-9_-]+", key) or key in overrides:
            raise ValueError(f"Invalid or duplicate asset key: {key}")
        if not 0 < path.stat().st_size <= 16 * 1024 * 1024:
            raise ValueError(f"Expected 1 byte to 16 MiB: {path}")
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        relative = quote(path.relative_to(root).as_posix())
        url = f"{base_url.rstrip('/')}/{relative}" if base_url else relative
        overrides[key] = {"url": url, "sha256": digest}
    return {"version": version, "overrides": overrides}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--base-url", default="")
    parser.add_argument("--version", type=int, default=time.time_ns() // 1_000_000)
    args = parser.parse_args()
    root = args.directory.resolve()
    if not root.is_dir() or not 0 <= args.version <= 2**53 - 1:
        parser.error("Provide an existing directory and a safe integer version")
    try:
        manifest = build(root, args.base_url, args.version)
    except ValueError as error:
        parser.error(str(error))
    output = root / "manifest.json"
    temp = output.with_suffix(".json.tmp")
    temp.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    temp.replace(output)
    print(f"{len(manifest['overrides'])} assets -> {output}")


if __name__ == "__main__":
    main()
