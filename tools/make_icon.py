"""生成应用图标（1024x1024，无透明通道）"""
import sys, math, os
from PIL import Image, ImageDraw, ImageFilter

S = 1024
out_dir = sys.argv[1]

def lerp(a, b, t): return tuple(int(a[i] + (b[i]-a[i])*t) for i in range(3))

# 背景：对角渐变 靛蓝 -> 紫 -> 粉
img = Image.new("RGB", (S, S))
px = img.load()
c1, c2, c3 = (70, 90, 255), (150, 80, 255), (255, 100, 170)
for y in range(S):
    for x in range(S):
        t = (x + y) / (2 * S)
        px[x, y] = lerp(c1, c2, t*2) if t < 0.5 else lerp(c2, c3, (t-0.5)*2)

# 柔和光斑
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
g = ImageDraw.Draw(glow)
g.ellipse((-150, -200, 600, 500), fill=(120, 220, 255, 150))
g.ellipse((500, 600, 1200, 1250), fill=(255, 150, 210, 140))
glow = glow.filter(ImageFilter.GaussianBlur(120))
img = Image.alpha_composite(img.convert("RGBA"), glow)

# 玻璃卡片
card = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(card)
box = (212, 180, 812, 844)
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shadow).rounded_rectangle((box[0]+10, box[1]+40, box[2]+10, box[3]+40), 110, fill=(40, 20, 120, 110))
shadow = shadow.filter(ImageFilter.GaussianBlur(40))
img = Image.alpha_composite(img, shadow)
d.rounded_rectangle(box, 110, fill=(255, 255, 255, 70), outline=(255, 255, 255, 190), width=8)
# 高光
hl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(hl).rounded_rectangle((box[0]+20, box[1]+20, box[2]-20, box[1]+230), 90, fill=(255, 255, 255, 60))
hl = hl.filter(ImageFilter.GaussianBlur(18))
img = Image.alpha_composite(img, card)
img = Image.alpha_composite(img, hl)

# 选项条
d = ImageDraw.Draw(img)
rows = [(330, False), (470, True), (610, False)]
for y, ok in rows:
    d.rounded_rectangle((300, y, 724, y+90), 45, fill=(255, 255, 255, 235 if ok else 120))
    cx, cy = 350, y + 45
    d.ellipse((cx-28, cy-28, cx+28, cy+28), fill=(46, 204, 133) if ok else (255, 255, 255, 200))
    if ok:
        d.line([(cx-14, cy+1), (cx-4, cy+12), (cx+16, cy-12)], fill=(255, 255, 255), width=9, joint="curve")
    d.rounded_rectangle((400, cy-10, 650 if ok else 600, cy+10), 10, fill=(120, 100, 230, 200) if ok else (255, 255, 255, 160))

# 星星
def star(cx, cy, r, fill):
    pts = []
    for i in range(10):
        rr = r if i % 2 == 0 else r * 0.45
        a = math.pi/5*i - math.pi/2
        pts.append((cx + math.cos(a)*rr, cy + math.sin(a)*rr))
    d.polygon(pts, fill=fill)
star(790, 230, 70, (255, 214, 70))
star(790, 230, 40, (255, 236, 150))

img.convert("RGB").save(os.path.join(out_dir, "AppIcon.png"))
print("ok")
