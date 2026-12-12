"""生成 API 24-25 用的传统 launcher PNG（品牌图标，替换模板默认图）。

自适应图标（mipmap-anydpi-v26）用的是 #FF7F50 背景 + 白色 book-open 线稿；
这里按同一套形状栅格化到 5 档密度，避免低版本设备显示 Flutter 默认图标。

用法：python tool/gen_launcher_icons.py [res 目录]
"""
import os
import sys

from PIL import Image, ImageDraw

ACCENT = (255, 127, 80, 255)
INK = (255, 253, 252, 255)

# 24x24 视口里的 book-open 轮廓（与 drawable/ic_launcher_foreground.xml 同源）
SPINE = [(12.0, 6.042), (12.0, 20.292)]
LEFT = [
    [(12.0, 6.042), (10.2, 5.2), (7.6, 3.9), (6.0, 3.75)],
    [(6.0, 3.75), (5.0, 3.75), (3.6, 3.95), (3.0, 4.262)],
    [(3.0, 4.262), (3.0, 18.512)],
    [(3.0, 18.512), (3.4, 17.7), (4.6, 17.6), (6.0, 18.0)],
    [(6.0, 18.0), (8.3, 18.0), (10.4, 18.9), (12.0, 20.292)],
]
RIGHT = [
    [(12.0, 6.042), (13.8, 5.2), (16.4, 3.9), (18.0, 3.75)],
    [(18.0, 3.75), (19.0, 3.75), (20.4, 3.95), (21.0, 4.262)],
    [(21.0, 4.262), (21.0, 18.512)],
    [(21.0, 18.512), (20.6, 17.7), (19.4, 17.6), (18.0, 18.0)],
    [(18.0, 18.0), (15.7, 18.0), (13.6, 18.9), (12.0, 20.292)],
]

DENSITIES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}
SUPERSAMPLE = 8
GLYPH_FRACTION = 0.60  # 图标里图形占的边长比例


def sample(seg, steps=48):
    """把 line / cubic 段采样成点列。"""
    if len(seg) == 2:
        (x0, y0), (x1, y1) = seg
        return [
            (x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps)
            for i in range(steps + 1)
        ]
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = seg
    pts = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        pts.append(
            (
                u**3 * x0 + 3 * u**2 * t * x1 + 3 * u * t**2 * x2 + t**3 * x3,
                u**3 * y0 + 3 * u**2 * t * y1 + 3 * u * t**2 * y2 + t**3 * y3,
            )
        )
    return pts


def render(size):
    s = size * SUPERSAMPLE
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    radius = s * 0.22
    d.rounded_rectangle([0, 0, s - 1, s - 1], radius=radius, fill=ACCENT)

    glyph = s * GLYPH_FRACTION
    offset = (s - glyph) / 2
    scale = glyph / 24.0

    def to_px(pt):
        return (offset + pt[0] * scale, offset + pt[1] * scale)

    width = max(1, round(s * 0.045))
    for path in (LEFT, RIGHT):
        for seg in path:
            pts = [to_px(p) for p in sample(seg)]
            d.line(pts, fill=INK, width=width, joint="curve")
    d.line([to_px(SPINE[0]), to_px(SPINE[1])], fill=INK, width=width)

    return img.resize((size, size), Image.LANCZOS)


def main():
    res = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(__file__), "..", "android", "app", "src", "main", "res"
    )
    for folder, size in DENSITIES.items():
        target = os.path.abspath(os.path.join(res, folder, "ic_launcher.png"))
        render(size).save(target, "PNG", optimize=True)
        print(f"{folder}/ic_launcher.png  {size}x{size}  {os.path.getsize(target)}B")


if __name__ == "__main__":
    main()
