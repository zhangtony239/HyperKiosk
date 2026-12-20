"""Magisk module zip packager with LF normalization and Unix permissions."""

from __future__ import annotations

import stat
import zipfile
from pathlib import Path

TEXT_LF_SUFFIXES = {".sh", ".prop", ".txt", ".md", ".xml"}


def parse_module_prop(prop_path: Path) -> dict[str, str]:
    props: dict[str, str] = {}
    if not prop_path.exists():
        return props
    for raw_line in prop_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        props[k.strip()] = v.strip()
    return props


def pack_magisk_module(module_dir: Path, dist_dir: Path) -> Path:
    if not module_dir.is_dir():
        raise FileNotFoundError(f"Module directory not found: {module_dir}")

    prop_path = module_dir / "module.prop"
    if not prop_path.exists():
        raise FileNotFoundError(f"module.prop not found in {module_dir}")

    props = parse_module_prop(prop_path)
    mod_name = props.get("name", "HyperKiosk").replace(" ", "_")
    version = props.get("version", "v0.1.0")
    out_zip = dist_dir / f"{mod_name}-{version}.zip"
    dist_dir.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for file_path in sorted(module_dir.rglob("*")):
            if not file_path.is_file():
                continue
            rel = file_path.relative_to(module_dir).as_posix()
            data = file_path.read_bytes()

            if file_path.suffix.lower() in TEXT_LF_SUFFIXES or file_path.name == "update-binary":
                data = data.replace(b"\r\n", b"\n").replace(b"\r", b"\n")

            zi = zipfile.ZipInfo(rel)
            zi.compress_type = zipfile.ZIP_DEFLATED
            # Force Unix create_system so Magisk/unzip respects permission bits.
            zi.create_system = 3
            mode = 0o755 if file_path.suffix.lower() == ".sh" else 0o644
            zi.external_attr = (stat.S_IFREG | mode) << 16
            zf.writestr(zi, data)

    return out_zip
