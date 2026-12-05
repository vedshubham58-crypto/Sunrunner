"""App icon: sunset sky + sun + dunes behind the Ember-7 render (tests/icon_shot.tscn).
Writes godot/icon.png (512), icon_192.png and the adaptive icon layers (432)."""
import numpy as np, os
from PIL import Image, ImageFilter, ImageDraw
G = os.path.join(os.path.dirname(__file__), "..", "godot")
S = 1024

def bg():
    y = np.linspace(0, 1, S)[:, None]
    stops = [(0, (16, 26, 66)), (0.35, (59, 46, 110)), (0.58, (184, 80, 122)), (0.74, (255, 173, 99))]
    img = np.zeros((S, S, 3))
    for c in range(3):
        img[:, :, c] = np.interp(y, [s[0] for s in stops], [s[1][c] for s in stops]) * np.ones((1, S))
    yy, xx = np.mgrid[0:S, 0:S]
    d = np.hypot(xx - S * 0.5, yy - S * 0.7) / S
    img += (np.clip(1 - d / 0.45, 0, 1) ** 2.2 * 140)[:, :, None] * np.array([1, 0.6, 0.3])
    img = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    dr = ImageDraw.Draw(img)
    dr.ellipse([S * 0.5 - 120, S * 0.7 - 120, S * 0.5 + 120, S * 0.7 + 120], fill=(255, 226, 170))
    # dunes
    xs = np.arange(S + 1)
    for k, (h, col) in enumerate([(0.74, (190, 90, 70)), (0.8, (154, 70, 50)), (0.88, (120, 52, 40))]):
        top = S * h + np.sin(xs / S * 6 + k * 2) * 26 + np.sin(xs / S * 13 + k) * 10
        dr.polygon([(0, S)] + [(x, top[x]) for x in xs] + [(S, S)], fill=col)
    return img.filter(ImageFilter.GaussianBlur(1.2))

b = bg()
fg = Image.open(os.path.join(G, "tests/out/icon_fg_raw.png")).convert("RGBA").resize((S, S), Image.LANCZOS)
icon = b.convert("RGBA")
icon.alpha_composite(fg)
icon.convert("RGB").resize((512, 512), Image.LANCZOS).save(os.path.join(G, "icon.png"))
icon.convert("RGB").resize((192, 192), Image.LANCZOS).save(os.path.join(G, "icon_192.png"))
b.resize((432, 432), Image.LANCZOS).save(os.path.join(G, "icon_adaptive_bg.png"))
# adaptive foreground: ship inside the middle 66 % safe zone
f = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
small = fg.resize((300, 300), Image.LANCZOS)
f.alpha_composite(small, (66, 66))
f.save(os.path.join(G, "icon_adaptive_fg.png"))
print("icons written")
