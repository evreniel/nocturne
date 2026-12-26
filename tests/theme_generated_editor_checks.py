"""Validate editor formats produced by the Nocturne theme renderers."""

from __future__ import annotations

from theme_check_common import expect


def check_nvim(
    label: str, text: str, tokens: dict[str, str], resolved: str, errors: list[str]
) -> None:
    expect(errors, label, text, f'vim.o.background = "{resolved}"')
    expect(errors, label, text, 'vim.g.colors_name = "nocturne"')
    expect(
        errors, label, text,
        f'set(0, "Normal", {{ fg = "{tokens["on_surface"]}", '
        f'bg = "{tokens["surface"]}" }})',
    )
    expect(
        errors, label, text,
        f'set(0, "Cursor", {{ fg = "{tokens["term_cursor_text"]}", '
        f'bg = "{tokens["term_cursor"]}" }})',
    )


def check_vim(
    label: str, text: str, tokens: dict[str, str], resolved: str, errors: list[str]
) -> None:
    expect(errors, label, text, f"set background={resolved}")
    expect(errors, label, text, 'let g:colors_name = "nocturne"')
    expect(
        errors, label, text,
        f"highlight Normal guifg={tokens['on_surface']} guibg={tokens['surface']}",
    )
    expect(
        errors, label, text,
        f"highlight Cursor guifg={tokens['term_cursor_text']} "
        f"guibg={tokens['term_cursor']}",
    )
