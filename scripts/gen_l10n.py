#!/usr/bin/env python3
"""Generate PexiovCore/Sources/PexiovCore/L10n.swift from Localizable.xcstrings.

Usage:
  python3 scripts/gen_l10n.py           # rewrite L10n.swift
  python3 scripts/gen_l10n.py --check   # verify L10n.swift is up to date (CI)
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Packages/PexiovCore/Sources/PexiovCore/Resources/Localizable.xcstrings"
OUTPUT = ROOT / "Packages/PexiovCore/Sources/PexiovCore/L10n.swift"
REQUIRED_LANGUAGES = ("zh-Hans", "zh-Hant", "en", "ja")
HELPER_KEYS = ("common.bookmarks_compact", "novel.bookmarks_compact")


def fail(message: str) -> None:
    print(f"gen_l10n: {message}", file=sys.stderr)
    raise SystemExit(1)


def localized_forms(entry: dict, key: str, language: str) -> list[tuple[str, str]]:
    loc = entry.get("localizations", {}).get(language)
    if not isinstance(loc, dict):
        fail(f"{key}: missing localization for {language}")
    forms: list[tuple[str, str]] = []
    unit = loc.get("stringUnit")
    if isinstance(unit, dict):
        if unit.get("state") != "translated":
            fail(f"{key} [{language}]: state is not translated")
        value = unit.get("value")
        if not isinstance(value, str) or not value.strip():
            fail(f"{key} [{language}]: empty stringUnit value")
        forms.append(("string", value))
    variations = loc.get("variations")
    if isinstance(variations, dict):
        for kind, variants in variations.items():
            if not isinstance(variants, dict):
                continue
            for form, form_entry in variants.items():
                form_unit = form_entry.get("stringUnit") if isinstance(form_entry, dict) else None
                if not isinstance(form_unit, dict):
                    fail(f"{key} [{language}]: invalid variations.{kind}.{form}")
                if form_unit.get("state") != "translated":
                    fail(f"{key} [{language}.{kind}.{form}]: state is not translated")
                value = form_unit.get("value")
                if not isinstance(value, str) or not value.strip():
                    fail(f"{key} [{language}.{kind}.{form}]: empty value")
                forms.append((f"{kind}.{form}", value))
    if not forms:
        fail(f"{key} [{language}]: no stringUnit or plural variations")
    return forms


def placeholder_signature(value: str, key: str) -> dict[int, str]:
    """Return {1-based argument index: placeholder type ('@' or 'lld')}."""
    result: dict[int, str] = {}
    next_index = 1
    i = 0
    while i < len(value):
        if value[i] != "%":
            i += 1
            continue
        if i + 1 < len(value) and value[i + 1] == "%":
            i += 2
            continue
        j = i + 1
        digits = ""
        while j < len(value) and value[j].isdigit():
            digits += value[j]
            j += 1
        index = next_index
        if j < len(value) and value[j] == "$":
            if not digits:
                fail(f"{key}: invalid positional placeholder in {value!r}")
            index = int(digits)
            j += 1
        modifiers_start = j
        while j < len(value) and value[j] in "lhqjzt":
            j += 1
        modifiers = value[modifiers_start:j]
        if j >= len(value):
            fail(f"{key}: unterminated placeholder in {value!r}")
        conversion = value[j]
        j += 1
        if conversion == "@":
            placeholder_type = "@"
        elif conversion in "diu" and modifiers == "ll":
            placeholder_type = "lld"
        else:
            fail(
                f"{key}: unsupported placeholder %{digits + '$' if digits else ''}"
                f"{modifiers}{conversion} in {value!r}"
            )
        if index in result and result[index] != placeholder_type:
            fail(f"{key}: conflicting placeholder types at argument {index}")
        result[index] = placeholder_type
        if index >= next_index:
            next_index = index + 1
        i = j
    return result


def symbol_name(key: str) -> str:
    parts: list[str] = []
    for index, segment in enumerate(key.replace(".", "_").split("_")):
        if not segment:
            fail(f"{key}: empty key segment")
        if index == 0 or not segment[0].isalpha():
            parts.append(segment)
        else:
            parts.append(segment[0].upper() + segment[1:])
    return "".join(parts)


def generate(catalog: dict) -> str:
    strings = catalog.get("strings")
    if not isinstance(strings, dict):
        fail("invalid catalog: missing strings")
    missing_helpers = [key for key in HELPER_KEYS if key not in strings]
    if missing_helpers:
        fail(f"missing helper keys: {', '.join(missing_helpers)}")

    lines = [
        "import Foundation",
        "",
        "/// 编译期强类型本地化符号表（与 `Localizable.xcstrings` 中的语义化 key 1:1 对应）。",
        "/// 所有属性与方法实时绑定 `LanguageSettings.shared`，支持应用内即时热切换与原生 CLDR 复数。",
        "/// 由 `scripts/gen_l10n.py` 根据 `Localizable.xcstrings` 生成，请勿手动编辑。",
        "public enum L10n {",
    ]
    seen_symbols: dict[str, str] = {}
    for key in sorted(k for k in strings if k not in HELPER_KEYS):
        entry = strings[key]
        signatures: dict[int, str] | None = None
        has_plural = False
        for language in REQUIRED_LANGUAGES:
            loc = entry.get("localizations", {}).get(language)
            if isinstance(loc, dict) and isinstance(loc.get("variations"), dict) and "plural" in loc["variations"]:
                has_plural = True
            for _, value in localized_forms(entry, key, language):
                signature = placeholder_signature(value, key)
                if signatures is None:
                    signatures = signature
                elif signature != signatures:
                    fail(
                        f"{key}: placeholder mismatch across localizations: "
                        f"{signatures} vs {signature} ({language})"
                    )
        signatures = signatures or {}
        expected_indexes = list(range(1, (max(signatures) if signatures else 0) + 1))
        if sorted(signatures) != expected_indexes:
            fail(f"{key}: non-contiguous placeholder indexes: {sorted(signatures)}")
        if has_plural:
            numeric_indexes = [index for index, kind in sorted(signatures.items()) if kind == "lld"]
            if numeric_indexes != [1]:
                fail(f"{key}: plural keys must have exactly one numeric placeholder at argument 1, got {numeric_indexes}")
        symbol = symbol_name(key)
        if symbol in seen_symbols:
            fail(f"symbol name collision: {symbol} for {key} and {seen_symbols[symbol]}")
        seen_symbols[symbol] = key

        n = len(signatures)
        if n == 0:
            lines.append(f'    public static var {symbol}: String {{ I18n.t("{key}") }}')
        elif n == 1:
            if signatures[1] == "lld" and has_plural:
                lines.append(f'    public static func {symbol}(_ count: Int) -> String {{ I18n.f("{key}", count) }}')
                lines.append(f'    public static func {symbol}(_ count: Int64) -> String {{ I18n.f("{key}", count) }}')
            else:
                lines.append(f'    public static func {symbol}(_ arg0: String) -> String {{ I18n.f("{key}", arg0) }}')
                lines.append(f'    public static func {symbol}(_ arg0: Int) -> String {{ I18n.f("{key}", arg0) }}')
                lines.append(f'    public static func {symbol}(_ arg0: Int64) -> String {{ I18n.f("{key}", arg0) }}')
        else:
            params: list[str] = []
            call_args: list[str] = []
            for index in range(1, n + 1):
                if signatures[index] == "lld":
                    name = "count" if index == 1 else f"count{index}"
                    params.append(f"_ {name}: Int")
                    call_args.append(f"String({name})")
                else:
                    name = f"arg{index - 1}"
                    params.append(f"_ {name}: String")
                    call_args.append(name)
            lines.append(
                f'    public static func {symbol}({", ".join(params)}) -> String '
                f'{{ I18n.f("{key}", {", ".join(call_args)}) }}'
            )

    lines.extend(
        [
            "",
            "    // MARK: - 自定义格式化辅助",
            "",
            "    /// 紧凑格式收藏数（`< 1000` 走精确复数模板，`>= 1000` 走 `AppFormat.compactCount` + `%@` 模板）。",
            "    public static func commonBookmarksCompact(_ count: Int, language: ResolvedLanguage? = nil) -> String {",
            "        let resolved = language ?? LanguageSettings.shared.safeResolved",
            "        if abs(count) < 1000 {",
            '            return I18n.formatCount("common.bookmarks", count: Int64(count), resolved: resolved)',
            "        }",
            '        return I18n.format("common.bookmarks_compact", args: [AppFormat.compactCount(count, language: resolved)], resolved: resolved)',
            "    }",
            "",
            "    /// 小说卡片紧凑格式收藏数（带前导 ` · `）。",
            "    public static func novelBookmarksCompact(_ count: Int, language: ResolvedLanguage? = nil) -> String {",
            "        let resolved = language ?? LanguageSettings.shared.safeResolved",
            "        if abs(count) < 1000 {",
            '            return I18n.formatCount("novel.bookmarks", count: Int64(count), resolved: resolved)',
            "        }",
            '        return I18n.format("novel.bookmarks_compact", args: [AppFormat.compactCount(count, language: resolved)], resolved: resolved)',
            "    }",
            "}",
            "",
        ]
    )
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if L10n.swift is out of date")
    args = parser.parse_args()
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    generated = generate(catalog)
    if args.check:
        current = OUTPUT.read_text(encoding="utf-8") if OUTPUT.exists() else ""
        if current != generated:
            fail(f"{OUTPUT.relative_to(ROOT)} is out of date; run `python3 scripts/gen_l10n.py`")
        print(f"gen_l10n: {OUTPUT.relative_to(ROOT)} is up to date")
        return
    OUTPUT.write_text(generated, encoding="utf-8")
    print(f"gen_l10n: wrote {OUTPUT.relative_to(ROOT)} ({len(generated.splitlines())} lines)")


if __name__ == "__main__":
    main()
