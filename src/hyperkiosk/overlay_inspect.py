"""Inspector for decoded Android RRO overlay APKs."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

from lxml import etree

ANDROID_NS = "http://schemas.android.com/apk/res/android"

DEFAULT_KEYWORDS = (
    "status_bar",
    "statusbar",
    "navigation_bar",
    "navbar",
    "nav_bar",
    "cutout",
    "notch",
    "inset",
    "safe_inset",
    "waterfall",
    "gesture",
    "height",
    "corner",
)


@dataclass
class OverlayResource:
    qualifier: str
    res_type: str
    name: str
    value: str


@dataclass
class OverlayInfo:
    path: Path
    package: str = ""
    target_package: str = ""
    target_name: str = ""
    priority: str = ""
    is_static: str = ""
    category: str = ""
    required_prop_name: str = ""
    required_prop_value: str = ""
    resources: list[OverlayResource] = field(default_factory=list)
    total_resource_count: int = 0


def _attr(elem: etree._Element, name: str) -> str:
    return elem.get(f"{{{ANDROID_NS}}}{name}", "")


def inspect_decoded_dir(
    decoded_dir: Path,
    keywords: tuple[str, ...] = DEFAULT_KEYWORDS,
    include_all_resources: bool = False,
) -> OverlayInfo:
    info = OverlayInfo(path=decoded_dir)

    manifest_path = decoded_dir / "AndroidManifest.xml"
    if manifest_path.exists():
        tree = etree.parse(str(manifest_path))
        root = tree.getroot()
        info.package = root.get("package", "")
        overlay_el = root.find("overlay")
        if overlay_el is not None:
            info.target_package = _attr(overlay_el, "targetPackage")
            info.target_name = _attr(overlay_el, "targetName")
            info.priority = _attr(overlay_el, "priority")
            info.is_static = _attr(overlay_el, "isStatic")
            info.category = _attr(overlay_el, "category")
            info.required_prop_name = _attr(overlay_el, "requiredSystemPropertyName")
            info.required_prop_value = _attr(overlay_el, "requiredSystemPropertyValue")

    res_dir = decoded_dir / "res"
    if res_dir.exists():
        for values_dir in sorted(res_dir.glob("values*")):
            if not values_dir.is_dir():
                continue
            qualifier = values_dir.name
            for xml_file in sorted(values_dir.glob("*.xml")):
                if xml_file.name == "public.xml":
                    continue
                try:
                    tree = etree.parse(str(xml_file))
                except etree.XMLSyntaxError:
                    continue
                root = tree.getroot()
                for child in root:
                    if not isinstance(child.tag, str):
                        continue
                    res_type = child.tag
                    name = child.get("name", "")
                    if not name:
                        continue
                    if res_type == "item":
                        res_type = child.get("type", "item")
                    info.total_resource_count += 1
                    value = (child.text or "").strip()
                    if not value and len(child) > 0:
                        value = f"<{len(child)} items>"
                    lower_name = name.lower()
                    if include_all_resources or any(kw in lower_name for kw in keywords):
                        info.resources.append(
                            OverlayResource(
                                qualifier=qualifier,
                                res_type=res_type,
                                name=name,
                                value=value,
                            )
                        )

    return info
