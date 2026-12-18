#!/usr/bin/env python3
"""Daylight Compare 아이콘을 그려서 모든 플랫폼 아이콘을 만든다.

    python3 tool/icon/make_compare_icon.py

겹친 파랑 문서 두 장 + 양방향 화살표(비교) + 오른쪽 아래 고양이 발자국 도장. 그림은 이 파일이 직접 그린다
(고양이 원본 이미지가 필요 없다). 그린 글리프를 assets/icon/source_glyph.png(1024px)에 저장하고,
플랫폼별 크기·모양은 generate_icons.py의 함수를 그대로 쓴다. 다른 점은 둘이다:
  - 판(plate)은 보라 그라디언트 대신 크림색 단색이다.
  - Windows·Linux 아이콘은 판 없이 문서 모양만 쓴다.
daylight-pdf-flutter의 tool/icon/make_pdf_icon.py와 같은 방식이다(conventions/icons.md "도장 방식").
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_icons as gi  # noqa: E402
from make_icns import make_icns  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'src/DaylightCompare.App/Assets'

SS = 4096            # 그리는 캔버스 (180 단위 좌표 → SS)
K = SS / 180
WHITE = (255, 255, 255, 255)
BLUE = (0x2F, 0x7F, 0xD8, 255)       # 파랑(도장 테두리·발자국도 같은 색)
BLUE_DARK = (0x1B, 0x4F, 0x94, 255)  # 앞 문서
CREAM = (0xF3, 0xEE, 0xE8)


def pts(*xy: float) -> list[tuple[float, float]]:
    return [(xy[i] * K, xy[i + 1] * K) for i in range(0, len(xy), 2)]


def circle(d, cx, cy, r, fill) -> None:
    d.ellipse(((cx - r) * K, (cy - r) * K, (cx + r) * K, (cy + r) * K), fill=fill)


def ellipse(d, cx, cy, rx, ry, rot, fill) -> None:
    a = math.radians(rot)
    poly = []
    for i in range(72):
        t = 2 * math.pi * i / 72
        x, y = rx * math.cos(t), ry * math.sin(t)
        poly.append(((cx + x * math.cos(a) - y * math.sin(a)) * K,
                     (cy + x * math.sin(a) + y * math.cos(a)) * K))
    d.polygon(poly, fill=fill)


def paw(d, cx, cy, s, fill) -> None:
    ellipse(d, cx, cy + 8 * s, 12 * s, 10 * s, 0, fill)
    for dx, dy, rot in ((-15, -4, -20), (-6, -14, 0), (6, -14, 0), (15, -4, 20)):
        ellipse(d, cx + dx * s, cy + dy * s, 4.5 * s, 6 * s, rot, fill)


def stroke(d, xy, w, fill) -> None:
    d.line(pts(*xy), fill=fill, width=round(w * K), joint='curve')
    for i in range(0, len(xy), 2):
        circle(d, xy[i], xy[i + 1], w / 2, fill)


Y0 = 19              # 뒤 문서 위쪽 (180 좌표)
DY = 38              # 앞 문서를 아래로 내린 양. 도장이 아래로 삐져나와 전체 높이(약 91%)가 된다
STAMP_PX = 388.5     # 도장 바깥 지름(마스터 1024px 기준). daylight-pdf 아이콘의 값이며 모든 앱이 같다 (conventions/icons.md)


def draw_glyph() -> Image.Image:
    """도장 크기가 앱마다 같도록, 모양을 맞춰 키운 뒤의 도장 지름이 STAMP_PX가 되게 도장 배율을 조정한다."""
    sc = 1.0
    for _ in range(6):
        glyph, px = _draw(sc)
        if abs(px - STAMP_PX) < 0.5:
            break
        sc *= STAMP_PX / px
    return glyph


def _draw(sc: float) -> tuple[Image.Image, float]:
    page = Image.new('RGBA', (SS, SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(page)
    d.polygon(pts(14, Y0, 84, Y0, 104, Y0 + 20, 104, Y0 + 108, 14, Y0 + 108), fill=BLUE)                       # 뒤 문서
    d.polygon(pts(76, Y0 + DY, 146, Y0 + DY, 166, Y0 + DY + 20, 166, Y0 + DY + 108, 76, Y0 + DY + 108), fill=BLUE_DARK)  # 앞 문서
    stroke(d, [24, Y0 + 46, 52, Y0 + 46], 6, WHITE)                                      # 뒤 문서: →
    d.polygon(pts(52, Y0 + 36, 68, Y0 + 46, 52, Y0 + 56), fill=WHITE)
    stroke(d, [150, Y0 + DY + 40, 112, Y0 + DY + 40], 6, WHITE)                          # 앞 문서: ←
    d.polygon(pts(112, Y0 + DY + 30, 96, Y0 + DY + 40, 112, Y0 + DY + 50), fill=WHITE)
    page = page.rotate(6, resample=Image.BICUBIC, center=(90 * K, 90 * K))  # -6° (반시계)

    d = ImageDraw.Draw(page)
    circle(d, 136, 140, 32 * sc, BLUE)
    circle(d, 136, 140, 28 * sc, WHITE)
    paw(d, 136, 140 + 3 * sc, 0.8 * sc, BLUE)
    art = page.crop(page.getbbox())
    scale = gi.MASTER / max(art.size)
    return (gi.centre(Image.new('RGBA', (gi.MASTER, gi.MASTER), (0, 0, 0, 0)), gi.fit(art, gi.MASTER)),
            64 * sc * K * scale)


def cream_plate(size: int) -> Image.Image:
    return Image.new('RGB', (size, size), CREAM)


def main() -> None:
    glyph = draw_glyph()
    gi.ICON_DIR.mkdir(parents=True, exist_ok=True)
    glyph.save(gi.ICON_DIR / 'source_glyph.png')
    print('glyph    assets/icon/source_glyph.png')

    gi.gradient = cream_plate      # 판 색: 크림 단색
    gi.MAC_GLYPH = 730
    gi.DESKTOP_GLYPH_FRACTION = 0.80
    gi.WINDOWS_GLYPH_FRACTION = 1.0

    mac = gi.macos_icon(glyph)
    mac.save(gi.ICON_DIR / 'app_icon_1024.png')
    mac.resize((256, 256), Image.LANCZOS).save(gi.ICON_DIR / 'app_icon.png')

    ASSETS.mkdir(parents=True, exist_ok=True)
    frames = [gi.windows_icon(glyph, s) for s in gi.WINDOWS_ICON_SIZES]     # 판 없이 문서만
    frames[0].save(ASSETS / 'app_icon.ico', format='ICO',
                   sizes=[(s, s) for s in gi.WINDOWS_ICON_SIZES], append_images=frames[1:])
    mac.resize((256, 256), Image.LANCZOS).save(ASSETS / 'app_icon.png')      # 정보 창

    (ROOT / 'installer/macos').mkdir(parents=True, exist_ok=True)           # package-macos.sh가 .icns로 만든다
    mac.save(ROOT / 'installer/macos/app_icon_1024.png')
    make_icns()                                                             # installer/macos/AppIcon.icns (커밋해 둔다)
    (ROOT / 'installer/linux').mkdir(parents=True, exist_ok=True)
    linux = gi.centre(Image.new('RGBA', (gi.MASTER, gi.MASTER), (0, 0, 0, 0)), gi.fit(glyph, gi.MASTER))
    linux.resize((512, 512), Image.LANCZOS).save(ROOT / 'installer/linux/app_icon.png')
    print('assets/icon, src/DaylightCompare.App/Assets/app_icon.ico+png, installer/macos/app_icon_1024.png, installer/linux/app_icon.png')


if __name__ == '__main__':
    main()
