"""Static checks for the Nocturne SDDM theme and UWSM Niri environment."""

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SDDM_DIR = ROOT / "data/sddm/nocturne"
METADATA = {
    "Name": "Nocturne",
    "Author": "Evren",
    "License": "MIT",
    "Type": "sddm-theme",
    "MainScript": "Main.qml",
    "ConfigFile": "theme.conf",
    "Theme-Id": "nocturne",
    "Theme-API": "2.0",
    "QtVersion": "6",
}


def parse_metadata(text: str, errors: list[str]) -> dict[str, str]:
    values: dict[str, str] = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith(("#", ";", "[")) or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip()
    if not text.lstrip().startswith("[SddmGreeterTheme]"):
        errors.append("SDDM metadata: missing [SddmGreeterTheme] section")
    return values


def validate_sddm_theme(dark: dict[str, str], errors: list[str]) -> None:
    metadata_path = SDDM_DIR / "metadata.desktop"
    main_path = SDDM_DIR / "Main.qml"
    config_path = SDDM_DIR / "theme.conf"
    poster_path = ROOT / "data/wallpapers/Ellen.png"
    for path in (metadata_path, main_path, config_path, poster_path):
        if not path.is_file():
            errors.append(f"SDDM theme: missing {path.relative_to(ROOT)}")
            return
    metadata = parse_metadata(metadata_path.read_text(encoding="utf-8"), errors)
    for key, expected in METADATA.items():
        if metadata.get(key) != expected:
            errors.append(
                f"SDDM metadata: {key} expected {expected!r}, got {metadata.get(key)!r}"
            )
    config = config_path.read_text(encoding="utf-8")
    if "Background=Ellen.png" not in config:
        errors.append("SDDM theme.conf: Background must be Ellen.png")
    qml = main_path.read_text(encoding="utf-8")
    for token, label in (
        ("Ellen.png", "poster source"),
        ("sddm.login(", "login call"),
        ("userModel.lastUser", "last user"),
        ("sessionModel", "session model"),
        ("sddm.powerOff()", "power off action"),
        ("sddm.reboot()", "reboot action"),
        ("sddm.suspend()", "suspend action"),
        ("sddm.hibernate()", "hibernate action"),
        ("ListModel", "power model"),
        ("required property string glyph", "power glyph role"),
        ("required property string label", "power label role"),
        ("required property string action", "power action role"),
    ):
        if token not in qml:
            errors.append(f"SDDM Main.qml: missing {label} ({token})")
    if "modelData" in qml:
        errors.append("SDDM Main.qml: delegates must use required model roles instead of modelData")
    colors = {
        "surface": dark["surface"],
        "surface container": dark["surface_container"],
        "on surface": dark["on_surface"],
        "on surface variant": dark["on_surface_variant"],
        "outline variant": dark["outline_variant"],
        "primary": dark["primary"],
        "on primary": dark["on_primary"],
        "hover": dark["hover"],
        "error": dark["error"],
    }
    for label, color in colors.items():
        if color not in qml:
            errors.append(f"SDDM Main.qml: missing Nocturne Crimson {label} {color}")
    lowered = qml.lower()
    for forbidden in ("keyitdev", "sddm-astronaut", "numberanimation",
                      "rotationanimation", "propertyanimation", "behavior on"):
        if forbidden in lowered:
            errors.append(f"SDDM Main.qml: forbidden animation or credit token {forbidden}")
    links = (ROOT / "data/integration/links.tsv").read_text(encoding="utf-8")
    if (
        "niri\t.config/uwsm/env-niri.d/nocturne\t"
        "data/integration/uwsm-niri-env.sh"
    ) not in links:
        errors.append("UWSM integration: missing env-niri.d/nocturne link")
    env_file = ROOT / "data/integration/uwsm-niri-env.sh"
    if not env_file.is_file():
        errors.append("UWSM integration: missing uwsm-niri-env.sh")
    else:
        env_text = env_file.read_text(encoding="utf-8")
        if 'export NIRI_CONFIG="${HOME}/.config/nocturne/niri/config.kdl"' not in env_text:
            errors.append("UWSM integration: NIRI_CONFIG export missing")
        if 'export NOCTALIA_CONFIG_HOME="${HOME}/.config/nocturne"' not in env_text:
            errors.append("UWSM integration: NOCTALIA_CONFIG_HOME export missing")
        if 'export KITTY_CONFIG_DIRECTORY="${HOME}/.config/nocturne/kitty"' not in env_text:
            errors.append("UWSM integration: KITTY_CONFIG_DIRECTORY export missing")
        if 'export TERMINAL="kitty"' not in env_text:
            errors.append("UWSM integration: TERMINAL export missing")
    service_file = ROOT / "data/integration/niri.service.conf"
    if not service_file.is_file():
        errors.append("Niri integration: missing niri.service.conf")
    else:
        service_text = service_file.read_text(encoding="utf-8")
        for needle in (
            'Environment="NOCTALIA_CONFIG_HOME=%h/.config/nocturne"',
            'Environment="KITTY_CONFIG_DIRECTORY=%h/.config/nocturne/kitty"',
            'Environment="TERMINAL=kitty"',
        ):
            if needle not in service_text:
                errors.append(f"Niri integration: missing {needle}")
    if (
        "kitty\t.local/bin/kitty\tdata/integration/wrapper.sh"
        not in links
    ):
        errors.append("Integration: missing kitty wrapper link")


def validate_sddm_and_uwsm(dark: dict[str, str], errors: list[str]) -> None:
    validate_sddm_theme(dark, errors)
