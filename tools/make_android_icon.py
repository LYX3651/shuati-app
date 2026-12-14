"""生成安卓自适应图标（背景 + 前景）与旧版图标"""
import sys, os, math
from PIL import Image, ImageDraw, ImageFilter

res = sys.argv[1]
S = 1024

def lerp(a, b, t): return tuple(int(a[i] + (b[i]-a[i])*t) for i in range(3))

def background():
    img = Image.new("RGB", (S, S))
    px = img.load()
    c1, c2, c3 = (70, 90, 255), (150, 80, 255), (255, 100, 170)
    for y in range(S):
        for x in range(S):
            t = (x + y) / (2 * S)
            px[x, y] = lerp(c1, c2, t*2) if t < 0.5 else lerp(c2, c3, (t-0.5)*2)
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    g.ellipse((-150, -200, 600, 500), fill=(120, 220, 255, 150))
    g.ellipse((500, 600, 1200, 1250), fill=(255, 150, 210, 140))
    glow = glow.filter(ImageFilter.GaussianBlur(120))
    return Image.alpha_composite(img.convert("RGBA"), glow)

def foreground(scale):
    """在透明画布中心绘制玻璃卡片，scale 控制占比"""
    fg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    def T(v): return S/2 + (v - S/2) * scale
    box = (T(212), T(180), T(812), T(844))
    r = 110 * scale
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((box[0]+8, box[1]+30, box[2]+8, box[3]+30), r, fill=(40, 20, 120, 110))
    fg = Image.alpha_composite(fg, shadow.filter(ImageFilter.GaussianBlur(30)))
    card = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle(box, r, fill=(255, 255, 255, 80), outline=(255, 255, 255, 200), width=int(8*scale)+1)
    fg = Image.alpha_composite(fg, card)
    d = ImageDraw.Draw(fg)
    for y, ok in [(330, False), (470, True), (610, False)]:
        d.rounded_rectangle((T(300), T(y), T(724), T(y+90)), 45*scale, fill=(255, 255, 255, 240 if ok else 200))
        cx, cy = T(350), T(y+45)
        rr = 28*scale
        d.ellipse((cx-rr, cy-rr, cx+rr, cy+rr), fill=(46, 204, 133) if ok else (200, 190, 255))
        if ok:
            d.line([(cx-14*scale, cy), (cx-4*scale, cy+11*scale), (cx+16*scale, cy-12*scale)], fill=(255, 255, 255), width=int(9*scale)+1)
            d.rounded_rectangle((T(400), cy-10*scale, T(650), cy+10*scale), 10*scale, fill=(120, 100, 230))
    pts = []
    for i in range(10):
        rad = (70 if i % 2 == 0 else 31) * scale
        a = math.pi/5*i - math.pi/2
        pts.append((T(790) + math.cos(a)*rad, T(230) + math.sin(a)*rad))
    d.polygon(pts, fill=(255, 214, 70))
    return fg

bg = background()
fg = foreground(0.72)   # 自适应图标安全区
os.makedirs(f"{res}/drawable-nodpi", exist_ok=True)
bg.convert("RGB").resize((432, 432), Image.LANCZOS).save(f"{res}/drawable-nodpi/ic_launcher_bg.png")
fg.resize((432, 432), Image.LANCZOS).save(f"{res}/drawable-nodpi/ic_launcher_fg.png")
os.makedirs(f"{res}/mipmap-anydpi-v26", exist_ok=True)
open(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", "w", encoding="utf-8").write(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@drawable/ic_launcher_bg" />\n'
    '    <foreground android:drawable="@drawable/ic_launcher_fg" />\n'
    '</adaptive-icon>\n')

# 旧版（Android 7）圆角方形图标
legacy = Image.alpha_composite(bg, foreground(0.9))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, S, S), 220, fill=255)
legacy.putalpha(mask)
for name, px in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)]:
    os.makedirs(f"{res}/mipmap-{name}", exist_ok=True)
    legacy.resize((px, px), Image.LANCZOS).save(f"{res}/mipmap-{name}/ic_launcher.png")
print("ok")
