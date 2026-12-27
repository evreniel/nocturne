"""Generated GTK and Thunar CSS checks."""

from __future__ import annotations

from theme_check_common import expect


def check_gtk(contents: dict[str, str], tokens: dict[str, str], errors: list[str]) -> None:
    if "gtk.css" in contents:
        text = contents["gtk.css"]
        expect(errors, "generated gtk.css", text,
               f'@define-color accent_color {tokens["primary"]};')
        expect(errors, "generated gtk.css", text,
               f'@define-color window_bg_color {tokens["surface"]};')
        expect(errors, "generated gtk.css", text,
               f'@define-color window_fg_color {tokens["on_surface"]};')
        expect(errors, "generated gtk.css", text, '@import "thunar.css";')
    if "thunar.css" in contents:
        text = contents["thunar.css"]
        expect(errors, "generated thunar.css", text,
               f'background-color: {tokens["surface"]};')
        expect(errors, "generated thunar.css", text,
               f'color: {tokens["primary"]};')
        expect(errors, "generated thunar.css", text,
               '.thunar .titlebar,\n.thunar headerbar {\n'
               f'    background-color: {tokens["surface"]};')
        expect(errors, "generated thunar.css", text,
               '.thunar header.top {\n'
               f'    background-color: {tokens["surface"]};')
        expect(errors, "generated thunar.css", text,
               '.thunar .frame.standard-view')
