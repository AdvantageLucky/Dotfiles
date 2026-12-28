#!/usr/bin/env python3
"""Draws the paper scraps of the bar into assets/ (needs pillow, numpy and scipy).
Every PNG is H px tall, shadow and tape included, so the layer only stacks text on top."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "assets")
LILAC = "#d5caec"
CREAM, PINK, TAPE, SHADOW, PENCIL = "#f4ecd8", "#e9c6cb", (230, 200, 120), "#0d0620", "#a8323f"
H, S, M = 52, 4, 10          # image height, supersampling, side margin
TOP, PAPER = 5, 33           # paper offset and height inside the image


def scrap(width, color, angle, seed, tapes=()):
    """width: total image width; tapes: (x center, y center, length, angle)"""
    rnd = np.random.default_rng(seed)
    W, w = width * S, (width - 2 * M) * S

    def edge(n):
        fine = nd.gaussian_filter1d(rnd.normal(size=n), 5) * 9
        return fine + nd.gaussian_filter1d(rnd.normal(size=n), 40) * 22

    n, m, x0, y0, h = w // 4, PAPER, M * S, TOP * S, PAPER * S
    t, b = edge(w)[::4], edge(w)[::4]
    l, r = edge(h)[::4], edge(h)[::4]
    pts = [(x0 + i * 4, y0 + t[i]) for i in range(n)] + [(x0 + w + r[i], y0 + i * 4) for i in range(m)]
    pts += [(x0 + w - i * 4, y0 + h + b[i]) for i in range(n)] + [(x0 + l[i], y0 + h - i * 4) for i in range(m)]
    mask = Image.new("L", (W, H * S), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    # the torn rim: white fibre of uneven width around the colored face
    rim = nd.gaussian_filter(rnd.normal(size=(H * S, W)), 9)
    dist = nd.distance_transform_edt(np.asarray(mask) > 0)
    face = Image.fromarray(((dist > 5 + rim * 60) * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(2))
    rot = dict(resample=Image.BICUBIC, center=(W / 2, H * S / 2))
    small = lambda im: im.rotate(angle, **rot).resize((width, H), Image.LANCZOS)
    mask, face = small(mask), small(face)
    im = Image.composite(Image.new("RGB", (width, H), color), Image.new("RGB", (width, H), "#fffaf0"), face)
    grain = nd.gaussian_filter(rnd.normal(size=(H, width)), 0.8) * 7 + nd.gaussian_filter(rnd.normal(size=(H, width)), 7) * 30
    im = Image.fromarray((np.asarray(im) + grain[..., None]).clip(0, 255).astype("uint8")).convert("RGBA")
    im.putalpha(mask)
    out = Image.new("RGBA", (width, H))
    a = Image.new("L", (width, H))
    a.paste(mask, (2, 4))
    sh = Image.new("RGBA", (width, H), SHADOW)
    sh.putalpha(a.filter(ImageFilter.GaussianBlur(2.5)).point(lambda v: int(v * 0.6)))
    out = Image.alpha_composite(Image.alpha_composite(out, sh), im)
    for cx, cy, length, ang in tapes:
        layer = Image.new("RGBA", (W, H * S))
        q = Image.new("RGBA", (length * S, 14 * S), TAPE + (165,))
        d = ImageDraw.Draw(q)
        for x in range(0, length * S, 11):
            d.line((x, 0, x, 14 * S), fill=(255, 240, 190, 45), width=3)
        for y in range(0, 14 * S, 8):       # zigzag cut
            for x in (0, length * S):
                d.polygon([(x, y), (x + (6 if x == 0 else -6), y + 4), (x, y + 8)], fill=(0, 0, 0, 0))
        q = q.rotate(ang, expand=True, resample=Image.BICUBIC)
        layer.paste(q, (int(cx * S - q.width / 2), int(cy * S - q.height / 2)))
        out = Image.alpha_composite(out, layer.resize((width, H), Image.LANCZOS))
    return out


def pencil_circle(seed=4):
    """an open, slightly shaky loop, as if circled by hand"""
    w, h, k = 30, 28, 8
    im = Image.new("RGBA", (w * k, h * k))
    d, rnd = ImageDraw.Draw(im), np.random.default_rng(seed)
    a = np.linspace(-2.3, 2 * np.pi - 1.75, 160)
    wob = nd.gaussian_filter1d(rnd.normal(size=160), 14) * 5
    grow = np.linspace(-0.7, 0.9, 160)
    for i in range(160):
        x = (w / 2 + (11.5 + grow[i] + wob[i]) * np.cos(a[i])) * k
        y = (h / 2 + (10 + grow[i] + wob[i]) * np.sin(a[i])) * k
        s = (0.95 + 0.25 * np.sin(i / 25)) * k * 0.9
        d.ellipse((x - s, y - s, x + s, y + s), fill=PENCIL)
    return im.resize((w, h), Image.LANCZOS)


def card(icons, seed):
    """a small paper card for a column: 24 px per icon, 32 px tall"""
    w, h, k = icons * 24 + 10, 34, 6
    rnd = np.random.default_rng(seed)
    e = lambda n: nd.gaussian_filter1d(rnd.normal(size=n), 3) * 5
    x0, y0, x1, y1 = 3 * k, 2 * k, (w - 3) * k, (h - 4) * k
    xs, ys = np.linspace(x0, x1, w), np.linspace(y0, y1, h)
    pts = list(zip(xs, y0 + e(w))) + list(zip(x1 + e(h), ys)) + list(zip(xs[::-1], y1 + e(w))) + list(zip(x0 + e(h), ys[::-1]))
    m = Image.new("L", (w * k, h * k), 0)
    ImageDraw.Draw(m).polygon([tuple(map(float, p)) for p in pts], fill=255)
    m = m.rotate(rnd.uniform(-1.6, 1.6) / icons, resample=Image.BICUBIC).resize((w, h), Image.LANCZOS)
    face = Image.new("RGBA", (w, h), "#fdf8ec")
    face.putalpha(m)
    a = Image.new("L", (w, h))
    a.paste(m, (1, 2))
    sh = Image.new("RGBA", (w, h), "#5a2f45")
    sh.putalpha(a.filter(ImageFilter.GaussianBlur(1.3)).point(lambda v: int(v * 0.5)))
    return Image.alpha_composite(sh, face)


def pencil_line(w=24, h=6, k=8):
    im = Image.new("RGBA", (w * k, h * k))
    d, rnd = ImageDraw.Draw(im), np.random.default_rng(3)
    y = nd.gaussian_filter1d(rnd.normal(size=200), 22) * 9
    for i in range(200):
        x, s = (2 + (w - 4) * i / 199) * k, (0.85 + 0.3 * np.sin(i / 40)) * k
        d.ellipse((x - s, h * k / 2 + y[i] * 1.5 - i * 0.05 - s, x + s, h * k / 2 + y[i] * 1.5 - i * 0.05 + s), fill=PENCIL)
    return im.resize((w, h), Image.LANCZOS)


def cassette(w=40, h=26, k=8):
    """tape shell; the reels are painted on top by the bar, inside the window"""
    im = Image.new("RGBA", (w * k, h * k))
    d = ImageDraw.Draw(im)
    R = lambda x0, y0, x1, y1, r, **kw: d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), r * k, **kw)
    R(1, 1, w - 1, h - 1, 2, fill="#3a2a52")
    R(3, 3, w - 3, h - 6, 1.2, fill="#e6c566")
    R(5, 5, w - 5, h - 6, 1, fill="#fdf8ec")
    d.polygon([(10 * k, (h - 1) * k), (12 * k, (h - 5) * k), ((w - 12) * k, (h - 5) * k), ((w - 10) * k, (h - 1) * k)], fill="#241735")
    return im.resize((w, h), Image.LANCZOS)


def hub(s=8, k=16):
    """reel hub with three teeth, so the turning is visible"""
    im = Image.new("RGBA", (s * k, s * k))
    d, c = ImageDraw.Draw(im), s * k / 2
    d.ellipse((k * .5, k * .5, (s - .5) * k, (s - .5) * k), fill="#fdf8ec")
    for a in (0, 2.094, 4.189):
        d.line((c, c, c + np.cos(a) * 3.3 * k, c + np.sin(a) * 3.3 * k), fill=PENCIL, width=int(1.5 * k))
    return im.resize((s, s), Image.LANCZOS)


def speaker(s=14, k=16):
    im = Image.new("RGBA", (s * k, s * k))
    d = ImageDraw.Draw(im)
    d.polygon([(x * k, y * k) for x, y in ((1, 4.6), (5, 4.6), (11, .8), (11, 13.2), (5, 9.4), (1, 9.4))], fill="#2a1a3f")
    return im.resize((s, s), Image.LANCZOS)


def strike(w=46, h=20, k=8):
    """the pencil stroke that crosses out the muted volume"""
    im = Image.new("RGBA", (w * k, h * k))
    d, rnd = ImageDraw.Draw(im), np.random.default_rng(8)
    y = nd.gaussian_filter1d(rnd.normal(size=300), 25) * 10
    for i in range(300):
        x, s = (2 + (w - 4) * i / 299) * k, (0.9 + 0.25 * np.sin(i / 50)) * k
        cy = (h - 4 - (h - 8) * i / 299) * k + y[i] * 2
        d.ellipse((x - s, cy - s, x + s, cy + s), fill=PENCIL)
    return im.resize((w, h), Image.LANCZOS)


def daisy(size=44):
    """the daisy Reze holds, cut out of the original wallpaper"""
    src = Image.open(os.path.expanduser("~/Pictures/Wallpapers/reze.jpg")).convert("RGB")
    cx, cy, R = 2021, 204, 158
    c = src.crop((cx - R, cy - R, cx + R, cy + R))
    a = np.asarray(c).astype(int)
    yy, xx = np.mgrid[-R:R, -R:R]
    d = np.hypot(xx, yy)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    m = (((g > 125) & (r - g < 9) & (b > 110)) | (d < 50)) & (d < R - 4)
    m = nd.binary_opening(m, iterations=4)
    lab, n = nd.label(m)
    m = nd.binary_fill_holes(lab == lab[R, R])
    rgba = c.convert("RGBA")
    rgba.putalpha(Image.fromarray((m * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(1.5)))
    rgba = rgba.crop(rgba.getbbox()).rotate(-14, expand=True, resample=Image.BICUBIC)
    rgba.thumbnail((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size + 6, H))
    p = ((size - rgba.width) // 2 + 2, (H - 4 - rgba.height) // 2)
    al = Image.new("L", out.size)
    al.paste(rgba.getchannel("A"), (p[0] + 2, p[1] + 3))
    sh = Image.new("RGBA", out.size, SHADOW)
    sh.putalpha(al.filter(ImageFilter.GaussianBlur(2)).point(lambda v: int(v * 0.55)))
    top = Image.new("RGBA", out.size)
    top.paste(rgba, p)
    return Image.alpha_composite(sh, top)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for w in range(120, 521, 20):               # workspaces + name of the active one
        scrap(w, CREAM, -0.9 if w < 240 else -0.4, 20 + w).save(f"{OUT}/spaces{w}.png")
    for w in range(160, 721, 40):               # minimap + title
        scrap(w, PINK, 0.35, 60 + w, [(26, 9, 40, 28)]).save(f"{OUT}/mid{w}.png")
    scrap(262, CREAM, -0.5, 7, [(240, 11, 40, -30)]).save(f"{OUT}/status.png")
    for n in range(1, 7):                       # one card per column, n stacked windows
        card(n, 30 + n).save(f"{OUT}/card{n}.png")
    pencil_line().save(f"{OUT}/underline.png")
    for w in range(120, 261, 20):               # now playing
        scrap(w, LILAC, 0.6, 90 + w, [(w - 24, 9, 34, 24)]).save(f"{OUT}/music{w}.png")
    cassette().save(f"{OUT}/cassette.png")
    hub().save(f"{OUT}/hub.png")
    speaker().save(f"{OUT}/speaker.png")
    strike().save(f"{OUT}/strike.png")
    pencil_circle().save(f"{OUT}/circle.png")
    daisy().save(f"{OUT}/daisy.png")
