"""Collector logo (400x400 PNG, framed) and in-game icon (64x64 TGA, frameless). Original artwork:
a gold star (collected) over four parchment collection slots, one still empty, on our forest green.
    python make_logo.py <pylibs> <out dir>"""
import math, os, sys
sys.path.insert(0, sys.argv[1])
from PIL import Image, ImageDraw, ImageFilter, ImageChops

OUT = sys.argv[2]


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def radial(size, inner, outer, cx=0.5, cy=0.45, power=1.4):
    small = 160
    img = Image.new("RGB", (small, small))
    px = img.load()
    for y in range(small):
        for x in range(small):
            d = math.hypot(x / small - cx, y / small - cy) / 0.75
            px[x, y] = lerp(inner, outer, min(1, d) ** power)
    return img.resize((size, size), Image.BICUBIC)


def gradient(W, top, bottom, horizontal=False):
    g = Image.new("RGB", (1, 256))
    for y in range(256):
        g.putpixel((0, y), lerp(top, bottom, y / 255))
    g = g.resize((W, W))
    return g.rotate(90) if horizontal else g


def shaded(W, S, mask, top, bottom, outline, width, shadow=True, highlight=0.45):
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    if shadow:
        sh = ImageChops.offset(mask.filter(ImageFilter.GaussianBlur(8 * S)), 0, max(1, int(6 * S))).point(lambda v: v * 0.7)
        layer.paste((0, 0, 0, 255), (0, 0), sh)
    if width:
        layer.paste(outline + (255,), (0, 0), mask.filter(ImageFilter.MaxFilter(int(width) * 2 + 1)))
    layer.paste(gradient(W, top, bottom), (0, 0), mask)
    if highlight:
        hi = ImageChops.subtract(mask, ImageChops.offset(mask, 0, max(1, int(5 * S)))).filter(ImageFilter.GaussianBlur(1.5 * S))
        layer.paste((255, 250, 225, 255), (0, 0), hi.point(lambda v: v * highlight))
    return layer


def emblem(size, framed):
    """Draws in a 400-unit space scaled to size*4, then downsamples."""
    S = size * 4 / 400
    W = int(400 * S)
    u = lambda v: int(v * S)
    canvas = radial(W, (44, 92, 60), (7, 20, 13)).convert("RGBA")
    if framed:
        tex = Image.new("L", (W, W), 0)
        td = ImageDraw.Draw(tex)
        for i in range(-W, W, u(22)):
            td.line([(i, 0), (i + W, W)], fill=14, width=max(1, u(3)))
        canvas = Image.composite(Image.new("RGBA", (W, W), (255, 255, 255, 255)), canvas, tex.filter(ImageFilter.GaussianBlur(S)))
        frame = Image.new("L", (W, W), 0)
        fd = ImageDraw.Draw(frame)
        fd.rounded_rectangle([u(10), u(10), W - u(10), W - u(10)], radius=u(56), fill=255)
        fd.rounded_rectangle([u(25), u(25), W - u(25), W - u(25)], radius=u(44), fill=0)
        canvas.alpha_composite(shaded(W, S, frame, (250, 214, 120), (150, 96, 30), (58, 34, 8), u(3), shadow=False))
        inner = Image.new("L", (W, W), 0)
        ImageDraw.Draw(inner).rounded_rectangle([u(34), u(34), W - u(34), W - u(34)], radius=u(38), outline=255, width=max(1, u(2)))
        canvas.paste((214, 170, 80, 255), (0, 0), inner.point(lambda v: v * 0.6))
        k = 1.0
    else:
        k = 1.12
    P = lambda x, y: (u(200 + (x - 200) * k), u(200 + (y - 200) * k))

    # four collection slots: three filled (parchment, as the other logos' scroll and bubbles), the last empty
    fills = [((246, 236, 208), (206, 186, 140)), ((246, 236, 208), (206, 186, 140)), ((246, 236, 208), (206, 186, 140)), None]
    for i, fill in enumerate(fills):
        x0, y0 = 92 + (i % 2) * 116, 92 + (i // 2) * 116
        m = Image.new("L", (W, W), 0)
        a, b = P(x0, y0), P(x0 + 100, y0 + 100)
        if fill:
            ImageDraw.Draw(m).rounded_rectangle([a, b], radius=u(16 * k), fill=255)
            canvas.alpha_composite(shaded(W, S, m, fill[0], fill[1], (74, 52, 22), u(3 * k), highlight=0.35))
        else:
            d = ImageDraw.Draw(m)
            d.rounded_rectangle([a, b], radius=u(16 * k), outline=255, width=max(1, u(5 * k)))
            for t in range(0, 100, 20):  # gaps make it dashed
                d.rectangle([P(x0 + t + 6, y0 - 4), P(x0 + t + 14, y0 + 104)], fill=0)
                d.rectangle([P(x0 - 4, y0 + t + 6), P(x0 + 104, y0 + t + 14)], fill=0)
            canvas.paste((226, 190, 110, 255), (0, 0), m.point(lambda v: v * 0.8))

    # the gold star, over the middle
    star = Image.new("L", (W, W), 0)
    pts = []
    for j in range(10):
        r = 112 if j % 2 == 0 else 48
        ang = -math.pi / 2 + j * math.pi / 5
        pts.append(P(200 + r * math.cos(ang), 206 + r * math.sin(ang)))
    ImageDraw.Draw(star).polygon(pts, fill=255)
    canvas.alpha_composite(shaded(W, S, star, (255, 232, 140), (196, 120, 24), (60, 30, 6), u(5 * k), highlight=0.5))

    if framed:
        corner = Image.new("L", (W, W), 0)
        ImageDraw.Draw(corner).rounded_rectangle([0, 0, W, W], radius=u(64), fill=255)
        final = Image.new("RGBA", (W, W), (12, 26, 17, 255))
        final.paste(canvas, (0, 0), corner)
        canvas = final
    return canvas.resize((size, size), Image.LANCZOS)


logo = emblem(400, True).convert("RGB")
logo.save(os.path.join(OUT, "collector-logo.png"), "PNG", optimize=True)
icon = emblem(64, False)
icon.save(os.path.join(OUT, "icon.tga"), "TGA", compression=None)
icon.save(os.path.join(OUT, "collector-icon-preview.png"))
icon.resize((18, 18), Image.LANCZOS).resize((72, 72), Image.NEAREST).save(os.path.join(OUT, "collector-icon-18px.png"))
print("saved")
