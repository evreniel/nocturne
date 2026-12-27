"""Static validation for shipped Nocturne component configs."""

from __future__ import annotations

from theme_json_checks import validate_json_configs
from theme_sddm_checks import validate_sddm_and_uwsm
from theme_syntax_checks import validate_syntax
from theme_text_checks import validate_text_configs
from theme_toml_checks import validate_toml_configs


def validate_static_configs(dark: dict[str, str], errors: list[str]) -> None:
    validate_json_configs(dark, errors)
    validate_toml_configs(dark, errors)
    validate_text_configs(errors)
    validate_syntax(errors)
    validate_sddm_and_uwsm(dark, errors)
