#!/usr/bin/env python3
"""Prepare Warm Editorial theme web fonts for AGY Remote.

Generates two compact static TTF files into the output directory (default: ``server/fonts``):
1. ``SourceSans3-Regular.ttf`` (~240 KB, OFL) — humanist sans body font for Warm theme.
2. ``NotoSerifSC-Headings.ttf`` (~1.6 MB, OFL) — lightweight serif heading subset derived from
   ``NotoSerifSC-Regular.ttf`` covering ASCII, punctuation, Japanese kana, and GB2312 Level-1
   (3,755 most common Simplified Chinese characters, ~99.9% heading coverage vs 24 MB full font).

Usage:
    python server/scripts/prepare_warm_fonts.py --source-serif path/to/NotoSerifSC-Regular.ttf
"""

from __future__ import annotations

import argparse
import sys
import urllib.request
from pathlib import Path

SOURCE_SANS_3_URL = (
    "https://fonts.gstatic.com/s/sourcesans3/v19/nwpBtKy2OAdR1K-IwhWudF-R9QMylBJAV3Bo8Ky461EN.ttf"
)


def build_heading_unicodes() -> set[int]:
    """Collect codepoints for ASCII, punctuation, JP kana, and GB2312 Level-1 (3,755 Hanzi)."""
    cps: set[int] = set()
    # Basic Latin + Latin-1 Supplement
    cps.update(range(0x0020, 0x007F))
    cps.update(range(0x00A0, 0x0100))
    # General Punctuation, Arrows, Box/Geometric basics, CJK Symbols & Punctuation
    cps.update(range(0x2000, 0x2070))
    cps.update(range(0x2190, 0x21A0))
    cps.update(range(0x3000, 0x3040))
    # Japanese Hiragana + Katakana
    cps.update(range(0x3040, 0x3100))
    # Halfwidth and Fullwidth Forms (fullwidth punctuation/digits/letters)
    cps.update(range(0xFF00, 0xFF60))

    # GB2312 Level-1 Simplified Chinese (rows 16-55 -> high byte 0xB0..0xD7, 3,755 chars)
    for high in range(0xB0, 0xD8):
        for low in range(0xA1, 0xFF):
            if high == 0xD7 and low >= 0xFA:
                continue
            try:
                ch = bytes([high, low]).decode("gb2312")
            except UnicodeDecodeError:
                continue
            if len(ch) == 1:
                cps.add(ord(ch))

    # Extra high-frequency technical / Japanese Kanji / UI characters outside GB2312-L1
    extras = (
        "臺體萬與專業叢東絲丟兩嚴喪個豐臨為麗舉麼義烏樂喬習鄉書買亂爭於虧雲亞產畝親褻"
        "億僅從侖倉儀們價眾優夥會傴傘偉傳傷倀倫傖偽佇體餘傭僉俠侶僥偵側僑儈儕儂俁"
        "儔儼倆儷儉債傾傯僂僨償儻儲兒兌兗黨蘭關興茲養獸兙內岡冊寫軍農冢馮沖決況凍淨"
        "凄涼凌減湊凜幾鳳鳧憑凱擊函鑿芻劃劉則剛創刪別剄刮剮制刷券剎刺刻劊劌劐劑勁"
        "動務勛勝勞勢勤勸勻匭匯匱區醫華協單賣盧衛卻厙廁廂厴廈廚廄廝縣參叄雙發變敘疊"
        "葉號嘆嘰吁後向嚇呂嗎吣噸聽啟吳呣咼員哢嗆嗚詠呶嚨嚀噝噥噦噯噴噸噹嚀嚇嚌嚐"
        "嚕嚙囂嚥嚦嚨嚮嚳嚴嚶囀囁囂囅囈蘇囑國圖圓聖場壞塊堅壇壩塢墳墜壟壘墾垧墊埡"
        "堖堧堽塋塏塓塒塗塚塢塤塵塹墊墜墮墳壙壘壚壜壞壟壢壩壯壺壽夠夢夥夾奪奮獎奧"
        "妝婦媽嫗嬡嫻嫵嬌嬈嬉嬋嬌嬙嬡嬤嬪嬰嬸嬾孃孌孫學孿寧寶實寵審憲宮寬賓寢對尋"
        "導壽將專尉尊層屜屢履屨屯屳岈岐崗峴嵐島嶗峽崍崑崗崙崛崢崳嵗嵕嵶嵷嵸嵹嵺嵻"
        "嵼嵽嵾嵿嶁嶃嶄嶇嶈嶊嶋嶌嶍嶎嶏嶐嶑嶒嶓嶔嶕嶖嶗嶘嶙嶚嶛嶜嶝嶞嶟嶠嶡嶢嶣嶤嶥"
        "確認設定画面選択言語検索編集削除保存一覧詳細履歴接続状態自動起動更新終了"
    )
    for ch in extras:
        cps.add(ord(ch))
    return cps


def download_source_sans_3(dest: Path) -> None:
    print(f"Downloading SourceSans3-Regular.ttf -> {dest} ...")
    req = urllib.request.Request(
        SOURCE_SANS_3_URL,
        headers={"User-Agent": "AGYRemote-FontPrep/1.0"},
    )
    with urllib.request.urlopen(req, timeout=45) as resp:
        data = resp.read()
    if len(data) < 50_000 or data[:4] not in (b"\x00\x01\x00\x00", b"OTTO", b"true"):
        raise RuntimeError(f"Unexpected SourceSans3 payload ({len(data)} bytes)")
    dest.write_bytes(data)
    print(f"Saved {dest.name}: {len(data):,} bytes")


def subset_serif_headings(source_serif: Path, dest: Path) -> None:
    try:
        from fontTools import subset as ft_subset
        from fontTools.ttLib import TTFont
    except ImportError as exc:
        raise RuntimeError(
            "fontTools is required to subset NotoSerifSC-Regular.ttf. "
            "Install it with: pip install fonttools"
        ) from exc

    if not source_serif.is_file():
        raise FileNotFoundError(f"Source serif font not found: {source_serif}")

    unicodes = build_heading_unicodes()
    print(f"Subsetting {source_serif.name} to {len(unicodes)} heading codepoints -> {dest} ...")
    font = TTFont(str(source_serif))
    options = ft_subset.Options()
    options.layout_features = ["kern", "liga", "ccmp", "locl", "vert", "vrt2"]
    options.hinting = False
    options.desubroutinize = False
    subsetter = ft_subset.Subsetter(options=options)
    subsetter.populate(unicodes=unicodes)
    subsetter.subset(font)
    font.save(str(dest))
    font.close()
    print(f"Saved {dest.name}: {dest.stat().st_size:,} bytes")


def main() -> int:
    parser = argparse.ArgumentParser(description="Prepare Warm Editorial fonts for AGY Remote.")
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "fonts",
        help="Output directory for generated .ttf files (default: server/fonts)",
    )
    parser.add_argument(
        "--source-serif",
        type=Path,
        default=None,
        help="Path to full NotoSerifSC-Regular.ttf for generating NotoSerifSC-Headings.ttf",
    )
    parser.add_argument(
        "--skip-source-sans",
        action="store_true",
        help="Skip downloading SourceSans3-Regular.ttf if already present",
    )
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    sans_dest = out_dir / "SourceSans3-Regular.ttf"
    if not args.skip_source_sans and not sans_dest.is_file():
        download_source_sans_3(sans_dest)

    if args.source_serif is not None:
        subset_serif_headings(args.source_serif, out_dir / "NotoSerifSC-Headings.ttf")
    else:
        print("Skipping NotoSerifSC-Headings.ttf (--source-serif not provided).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
