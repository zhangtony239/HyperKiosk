"""HyperKiosk command-line interface."""

from __future__ import annotations

import shutil
from pathlib import Path

import typer
from rich.console import Console
from rich.panel import Panel
from rich.table import Table

from . import __version__
from .module_pack import pack_magisk_module
from .overlay_inspect import DEFAULT_KEYWORDS, inspect_decoded_dir
from .toolchain import (
    PROJECT_ROOT,
    bootstrap_tools,
    get_all_statuses,
    run_apktool,
    run_uber_signer,
)

app = typer.Typer(
    name="hk",
    help="HyperKiosk: HyperOS true-fullscreen Magisk module & APK overlay toolkit.",
    no_args_is_help=True,
)
console = Console()


@app.command()
def doctor() -> None:
    """Check availability of Java, apktool, uber-apk-signer, jadx, and adb."""
    table = Table(title=f"HyperKiosk v{__version__} Toolchain Status")
    table.add_column("Tool", style="bold")
    table.add_column("Status")
    table.add_column("Source")
    table.add_column("Location / Info")

    for st in get_all_statuses():
        badge = "[green]OK[/green]" if st.found else "[red]MISSING[/red]"
        loc = str(st.path) if st.path else "-"
        if st.version:
            loc = f"{loc}\n[dim]{st.version}[/dim]"
        table.add_row(st.name, badge, st.source, loc)

    console.print(table)


@app.command()
def bootstrap(
    with_jadx: bool = typer.Option(False, "--with-jadx", help="Also download jadx CLI."),
    force: bool = typer.Option(False, "--force", help="Re-download tools even if present."),
) -> None:
    """Download portable Temurin JRE 21, apktool, and uber-apk-signer into tools/."""
    bootstrap_tools(with_jadx=with_jadx, force=force)
    doctor()


@app.command()
def decompile(
    target: Path = typer.Argument(
        Path("samples"),
        help="APK file or directory containing APKs to decode.",
    ),
    out_dir: Path = typer.Option(
        Path("work/decoded"),
        "--out",
        "-o",
        help="Output directory for decoded APKs.",
    ),
    with_src: bool = typer.Option(
        False,
        "--with-src",
        help="Decompile dex/smali as well (default skips dex for overlay APKs).",
    ),
) -> None:
    """Decode overlay APK(s) with apktool."""
    target = target if target.is_absolute() else PROJECT_ROOT / target
    out_dir = out_dir if out_dir.is_absolute() else PROJECT_ROOT / out_dir

    if target.is_file():
        apks = [target]
    elif target.is_dir():
        apks = sorted(target.glob("*.apk"))
    else:
        console.print(f"[red]Target not found:[/red] {target}")
        raise typer.Exit(1)

    if not apks:
        console.print(f"[yellow]No .apk files found in {target}[/yellow]")
        raise typer.Exit(0)

    out_dir.mkdir(parents=True, exist_ok=True)
    fw_dir = PROJECT_ROOT / "work" / "framework"
    fw_dir.mkdir(parents=True, exist_ok=True)
    for apk in apks:
        dest = out_dir / apk.stem
        console.print(f"[cyan]Decoding:[/cyan] {apk.name} -> {dest}")
        args = ["d", "-f", "-p", str(fw_dir)]
        if not with_src:
            args.append("-s")
        args.extend(["-o", str(dest), str(apk)])
        run_apktool(args)
        console.print(f"[green]Decoded:[/green] {apk.name}")


@app.command()
def inspect(
    target: Path = typer.Argument(
        Path("work/decoded"),
        help="Decoded overlay directory, or parent directory of decoded overlays.",
    ),
    all_res: bool = typer.Option(
        False,
        "--all",
        help="Show all resources instead of filtering by fullscreen/status-bar keywords.",
    ),
) -> None:
    """Inspect decoded overlay APK manifest metadata and key resources."""
    target = target if target.is_absolute() else PROJECT_ROOT / target
    if not target.exists():
        console.print(f"[red]Path not found:[/red] {target}")
        raise typer.Exit(1)

    if (target / "AndroidManifest.xml").exists():
        dirs = [target]
    else:
        dirs = sorted(p for p in target.iterdir() if p.is_dir() and (p / "AndroidManifest.xml").exists())

    if not dirs:
        console.print(f"[yellow]No decoded APK directories found in {target}[/yellow]")
        raise typer.Exit(0)

    summary = Table(title="Overlay Summary")
    summary.add_column("Dir", style="bold")
    summary.add_column("Package")
    summary.add_column("Target")
    summary.add_column("Priority")
    summary.add_column("Static")
    summary.add_column("Category")
    summary.add_column("Res (match/total)")

    infos = []
    for d in dirs:
        info = inspect_decoded_dir(d, keywords=DEFAULT_KEYWORDS, include_all_resources=all_res)
        infos.append(info)
        target_str = info.target_package
        if info.target_name:
            target_str = f"{target_str} ({info.target_name})"
        summary.add_row(
            d.name,
            info.package or "-",
            target_str or "-",
            info.priority or "-",
            info.is_static or "-",
            info.category or "-",
            f"{len(info.resources)}/{info.total_resource_count}",
        )

    console.print(summary)

    for info in infos:
        if not info.resources:
            continue
        res_table = Table(title=f"Resources: {info.path.name} ({info.package})")
        res_table.add_column("Qualifier", style="cyan")
        res_table.add_column("Type", style="magenta")
        res_table.add_column("Name", style="bold")
        res_table.add_column("Value")
        for r in info.resources:
            res_table.add_row(r.qualifier, r.res_type, r.name, r.value)
        console.print(res_table)


@app.command(name="build-overlay")
def build_overlay(
    src_dir: Path = typer.Argument(..., help="Decoded/source overlay directory containing apktool.yml."),
    out_dir: Path = typer.Option(Path("work/built"), "--out", "-o", help="Output directory."),
    sign: bool = typer.Option(True, "--sign/--no-sign", help="Zipalign and debug-sign with uber-apk-signer."),
) -> None:
    """Rebuild an overlay APK with apktool and optionally align/sign it."""
    src_dir = src_dir if src_dir.is_absolute() else PROJECT_ROOT / src_dir
    out_dir = out_dir if out_dir.is_absolute() else PROJECT_ROOT / out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    fw_dir = PROJECT_ROOT / "work" / "framework"
    fw_dir.mkdir(parents=True, exist_ok=True)
    unsigned_apk = out_dir / f"{src_dir.name}-unsigned.apk"
    console.print(f"[cyan]Building:[/cyan] {src_dir} -> {unsigned_apk}")
    run_apktool(["b", "-p", str(fw_dir), "-o", str(unsigned_apk), str(src_dir)])

    if sign:
        signed_dir = out_dir / "signed"
        signed_dir.mkdir(parents=True, exist_ok=True)
        console.print(f"[cyan]Aligning & signing:[/cyan] {unsigned_apk.name}")
        run_uber_signer(["-a", str(unsigned_apk), "-o", str(signed_dir)])
        console.print(Panel(f"Signed APK output in: [bold]{signed_dir}[/bold]", title="Done"))
    else:
        console.print(Panel(f"Unsigned APK output: [bold]{unsigned_apk}[/bold]", title="Done"))


@app.command(name="pack-module")
def pack_module(
    module_dir: Path = typer.Option(Path("module"), "--module-dir", help="Magisk module source directory."),
    dist_dir: Path = typer.Option(Path("dist"), "--dist-dir", help="Output directory for zip package."),
) -> None:
    """Package module/ into a flashable Magisk module zip (LF normalized)."""
    module_dir = module_dir if module_dir.is_absolute() else PROJECT_ROOT / module_dir
    dist_dir = dist_dir if dist_dir.is_absolute() else PROJECT_ROOT / dist_dir
    out_zip = pack_magisk_module(module_dir, dist_dir)
    console.print(f"[green]Packed Magisk module:[/green] {out_zip}")
