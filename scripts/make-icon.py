"""Uygulama ikonu: lacivert zemin, krem raf, beş kitap sırtı (temadaki renkler). 1024 px tek PNG üretir."""
import sys
from PIL import Image, ImageDraw

S = 1024
out = sys.argv[1]
img = Image.new("RGB", (S, S), (0x1C, 0x25, 0x41))
d = ImageDraw.Draw(img)
# hafif ışık: üstte biraz daha açık lacivert
for y in range(S):
    t = y / S
    c = tuple(int(a + (b - a) * t) for a, b in zip((0x2A, 0x36, 0x5C), (0x1C, 0x25, 0x41)))
    d.line([(0, y), (S, y)], fill=c)
spines = [(0x0F, 0x76, 0x6E), (0xE8, 0x5D, 0x4A), (0xF4, 0xA9, 0x26), (0xF8, 0xF3, 0xE9), (0x7B, 0x4F, 0xA0)]
heights = [470, 560, 420, 610, 500]
widths = [104, 112, 96, 128, 108]
shelf_y = 790
x = 190
for i, (c, h, w) in enumerate(zip(spines, heights, widths)):
    if i == 4:
        # son kitap yaslanmış
        book = Image.new("RGBA", (w, h), c + (255,))
        bd = ImageDraw.Draw(book)
        bd.rectangle([14, 60, w - 14, 74], fill=(255, 255, 255, 150))
        book = book.rotate(-9, expand=True, resample=Image.BICUBIC)
        img.paste(book, (x + 4, shelf_y - book.size[1]), book)
        break
    d.rounded_rectangle([x, shelf_y - h, x + w, shelf_y], radius=18, fill=c)
    band = (0x1C, 0x25, 0x41) if i == 3 else (255, 255, 255)
    d.rectangle([x + 16, shelf_y - h + 60, x + w - 16, shelf_y - h + 74], fill=band)
    d.rectangle([x + 16, shelf_y - h + 92, x + w - 16, shelf_y - h + 100], fill=band)
    x += w + 14
d.rounded_rectangle([150, shelf_y, S - 150, shelf_y + 30], radius=10, fill=(0xF4, 0xA9, 0x26))
img.save(out)
