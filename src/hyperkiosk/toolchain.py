"""Portable Android APK toolchain locator and bootstrapper."""

from __future__ import annotations

import json
import os
import shutil
import stat
import subprocess
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path

from rich.console import Console

console = Console()

PROJECT_ROOT = Path(__file__).resolve().parents[2]
TOOLS_DIR = PROJECT_ROOT / "tools"

# Official download endpoints (resolved dynamically where appropriate).
TEMURIN_JRE_API = (
    "https://api.adoptium.net/v3/binary/latest/21/ga/windows/x64/jre/hotspot/normal/eclipse"
    "?project=jdk"
)
APKTOOL_RELEASE_API = "https://api.github.com/repos/iBotPeaches/Apktool/releases/latest"
UBER_SIGNER_RELEASE_API = (
    "https://api.github.com/repos/patrickfav/uber-apk-signer/releases/latest"
)
JADX_RELEASE_API = "https://api.github.com/repos/skylot/jadx/releases/latest"

USER_AGENT = "HyperKiosk/0.1.0"


@dataclass
class ToolStatus:
    name: str
    found: bool
    path: Path | None
    source: str  # "tools" | "PATH" | "missing"
    version: str | None = None


def _find_in_tools(relative_glob: str) -> Path | None:
    if not TOOLS_DIR.exists():
        return None
    matches = sorted(TOOLS_DIR.glob(relative_glob))
    return matches[-1] if matches else None


def find_java() -> ToolStatus:
    local = _find_in_tools("jre*/bin/java.exe")
    if local:
        return ToolStatus("java", True, local, "tools", _probe_version([str(local), "-version"]))
    which = shutil.which("java")
    if which:
        p = Path(which)
        return ToolStatus("java", True, p, "PATH", _probe_version([str(p), "-version"]))
    return ToolStatus("java", False, None, "missing")


def find_apktool() -> ToolStatus:
    local = _find_in_tools("apktool/*.jar") or _find_in_tools("apktool*.jar")
    if local:
        return ToolStatus("apktool", True, local, "tools", local.name)
    which = shutil.which("apktool")
    if which:
        p = Path(which)
        return ToolStatus("apktool", True, p, "PATH", _probe_version([str(p), "--version"]))
    return ToolStatus("apktool", False, None, "missing")


def find_uber_signer() -> ToolStatus:
    local = _find_in_tools("uber-apk-signer/*.jar") or _find_in_tools("uber-apk-signer*.jar")
    if local:
        return ToolStatus("uber-apk-signer", True, local, "tools", local.name)
    return ToolStatus("uber-apk-signer", False, None, "missing")


def find_jadx() -> ToolStatus:
    local = _find_in_tools("jadx*/bin/jadx.bat")
    if local:
        return ToolStatus("jadx", True, local, "tools", local.parent.parent.name)
    which = shutil.which("jadx")
    if which:
        p = Path(which)
        return ToolStatus("jadx", True, p, "PATH")
    return ToolStatus("jadx", False, None, "missing")


def find_adb() -> ToolStatus:
    local = _find_in_tools("platform-tools/adb.exe")
    if local:
        return ToolStatus("adb", True, local, "tools", _probe_version([str(local), "version"]))
    which = shutil.which("adb")
    if which:
        p = Path(which)
        return ToolStatus("adb", True, p, "PATH", _probe_version([str(p), "version"]))
    return ToolStatus("adb", False, None, "missing")


def _probe_version(cmd: list[str]) -> str | None:
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            errors="replace",
            timeout=5,
            check=False,
        )
        out = (proc.stdout or proc.stderr or "").strip().splitlines()
        return out[0][:80] if out else None
    except (OSError, subprocess.SubprocessError):
        return None


def get_all_statuses() -> list[ToolStatus]:
    return [
        find_java(),
        find_apktool(),
        find_uber_signer(),
        find_jadx(),
        find_adb(),
    ]


def _http_get_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _download_file(url: str, dest: Path) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    tmp = dest.with_suffix(dest.suffix + ".part")
    with urllib.request.urlopen(req, timeout=120) as resp, open(tmp, "wb") as f:
        total = resp.headers.get("Content-Length")
        total_int = int(total) if total and total.isdigit() else None
        downloaded = 0
        while True:
            chunk = resp.read(1024 * 64)
            if not chunk:
                break
            f.write(chunk)
            downloaded += len(chunk)
        if total_int and downloaded != total_int:
            console.print(f"[yellow]Warning:[/yellow] expected {total_int} bytes, got {downloaded}")
    tmp.replace(dest)
    return dest


def _extract_zip(zip_path: Path, target_dir: Path) -> None:
    target_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path, "r") as zf:
        zf.extractall(target_dir)


def _resolve_latest_tag(repo: str) -> str:
    url = f"https://github.com/{repo}/releases/latest"
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=30) as resp:
        final_url = resp.geturl()
    if "/releases/tag/" not in final_url:
        raise RuntimeError(f"Could not resolve latest release tag for {repo}: {final_url}")
    return final_url.rsplit("/releases/tag/", 1)[-1]


def _find_release_asset(api_url: str, predicate) -> tuple[str, str]:
    try:
        data = _http_get_json(api_url)
        for asset in data.get("assets", []):
            name = asset.get("name", "")
            dl = asset.get("browser_download_url", "")
            if dl and predicate(name):
                return name, dl
    except Exception:
        pass
    raise RuntimeError(f"No matching release asset found at {api_url}")


def bootstrap_tools(with_jadx: bool = False, force: bool = False) -> None:
    """Download portable toolchain into tools/."""
    TOOLS_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Temurin JRE 21
    java = find_java()
    if force or not java.found:
        console.print("[cyan]Downloading portable Temurin JRE 21 (Windows x64)...[/cyan]")
        jre_zip = TOOLS_DIR / "_downloads" / "temurin-jre-21.zip"
        _download_file(TEMURIN_JRE_API, jre_zip)
        jre_extract = TOOLS_DIR / "jre21"
        if jre_extract.exists():
            shutil.rmtree(jre_extract)
        tmp_extract = TOOLS_DIR / "_downloads" / "jre_extract"
        if tmp_extract.exists():
            shutil.rmtree(tmp_extract)
        _extract_zip(jre_zip, tmp_extract)
        subdirs = [p for p in tmp_extract.iterdir() if p.is_dir()]
        if len(subdirs) == 1:
            shutil.move(str(subdirs[0]), str(jre_extract))
        else:
            shutil.move(str(tmp_extract), str(jre_extract))
        console.print(f"[green]Installed JRE:[/green] {jre_extract}")
    else:
        console.print(f"[green]Java already available:[/green] {java.path}")

    # 2. apktool.jar
    apktool = find_apktool()
    if force or apktool.source != "tools":
        console.print("[cyan]Fetching latest apktool.jar...[/cyan]")
        try:
            name, url = _find_release_asset(APKTOOL_RELEASE_API, lambda n: n.endswith(".jar"))
        except RuntimeError:
            tag = _resolve_latest_tag("iBotPeaches/Apktool")
            ver = tag.lstrip("v")
            name = f"apktool_{ver}.jar"
            url = f"https://github.com/iBotPeaches/Apktool/releases/download/{tag}/{name}"
        dest = TOOLS_DIR / "apktool" / name
        _download_file(url, dest)
        console.print(f"[green]Installed apktool:[/green] {dest}")
    else:
        console.print(f"[green]apktool already available:[/green] {apktool.path}")

    # 3. uber-apk-signer.jar
    signer = find_uber_signer()
    if force or not signer.found:
        console.print("[cyan]Fetching latest uber-apk-signer.jar...[/cyan]")
        try:
            name, url = _find_release_asset(UBER_SIGNER_RELEASE_API, lambda n: n.endswith(".jar"))
        except RuntimeError:
            tag = _resolve_latest_tag("patrickfav/uber-apk-signer")
            ver = tag.lstrip("v")
            name = f"uber-apk-signer-{ver}.jar"
            url = f"https://github.com/patrickfav/uber-apk-signer/releases/download/{tag}/{name}"
        dest = TOOLS_DIR / "uber-apk-signer" / name
        _download_file(url, dest)
        console.print(f"[green]Installed uber-apk-signer:[/green] {dest}")
    else:
        console.print(f"[green]uber-apk-signer already available:[/green] {signer.path}")

    # 4. Optional jadx
    if with_jadx:
        jadx = find_jadx()
        if force or not jadx.found:
            console.print("[cyan]Fetching latest jadx...[/cyan]")
            name, url = _find_release_asset(
                JADX_RELEASE_API,
                lambda n: n.startswith("jadx-") and n.endswith(".zip") and "gui" not in n.lower(),
            )
            dl_path = TOOLS_DIR / "_downloads" / name
            _download_file(url, dl_path)
            extract_dir = TOOLS_DIR / name.removesuffix(".zip")
            if extract_dir.exists():
                shutil.rmtree(extract_dir)
            _extract_zip(dl_path, extract_dir)
            console.print(f"[green]Installed jadx:[/green] {extract_dir}")
        else:
            console.print(f"[green]jadx already available:[/green] {jadx.path}")

    # Clean temp downloads
    dl_dir = TOOLS_DIR / "_downloads"
    if dl_dir.exists():
        shutil.rmtree(dl_dir, ignore_errors=True)


def run_apktool(args: list[str]) -> subprocess.CompletedProcess:
    apktool = find_apktool()
    if not apktool.found or not apktool.path:
        raise RuntimeError("apktool not found. Run `uv run hk bootstrap` first.")

    if apktool.path.suffix.lower() == ".jar":
        java = find_java()
        if not java.found or not java.path:
            raise RuntimeError("java not found. Run `uv run hk bootstrap` first.")
        cmd = [str(java.path), "-jar", str(apktool.path), *args]
    else:
        cmd = [str(apktool.path), *args]

    return subprocess.run(cmd, check=True)


def run_uber_signer(args: list[str]) -> subprocess.CompletedProcess:
    java = find_java()
    signer = find_uber_signer()
    if not java.found or not java.path:
        raise RuntimeError("java not found. Run `uv run hk bootstrap` first.")
    if not signer.found or not signer.path:
        raise RuntimeError("uber-apk-signer not found. Run `uv run hk bootstrap` first.")
    cmd = [str(java.path), "-jar", str(signer.path), *args]
    return subprocess.run(cmd, check=True)
