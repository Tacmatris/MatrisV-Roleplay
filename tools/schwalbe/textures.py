"""Alle Texturen prozedural erzeugen -> DDS mit Mipmaps + .ytd.xml"""
import io, os, struct, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from model import C

RGB = dict(cream=(222, 208, 180), black=(22, 22, 24), alu=(168, 168, 168), steel=(120, 120, 122), gold=(196, 176, 112), brass=(92, 70, 48), dark=(10, 10, 11), greyp=(150, 152, 144),
           rubber=(24, 24, 26), white=(232, 230, 224), red=(196, 22, 18), silver=(172, 173, 175), cast=(132, 130, 127), gun=(44, 44, 47), brown=(104, 70, 48), strap=(30, 30, 34), script=(232, 218, 172), lensred=(190, 14, 14))
SPEC = dict(cream=150, black=70, alu=190, steel=170, gold=210, brass=150, dark=8, greyp=60, rubber=28, white=110, red=110, silver=165, cast=120, gun=110, brown=25, strap=45, script=220, lensred=235)
rng = np.random.default_rng(3)
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'


def font(sz):
    try:
        return ImageFont.truetype(FONT, sz)
    except OSError:
        import matplotlib
        return ImageFont.truetype(os.path.join(matplotlib.get_data_path(), 'fonts/ttf/DejaVuSans-Bold.ttf'), sz)


def flat(n, c):
    return Image.new('RGB', (n, n), c)


def normal(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    N = np.stack([-gx, gy, np.ones_like(h)], -1)
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    return Image.fromarray(np.uint8(np.clip((N * .5 + .5) * 255, 0, 255)))


def noise(n, *sig):
    from scipy.ndimage import gaussian_filter
    a = np.zeros((n, n))
    for s, w in sig:
        x = gaussian_filter(rng.standard_normal((n, n)), s, mode='wrap')
        a += w * x / x.std()
    return a


def atlas(tab):
    im = np.zeros((256, 256, 3), np.uint8)
    for k, (x, y) in C.items():
        v = tab[k]
        im[y * 32:y * 32 + 32, x * 32:x * 32 + 32] = v if isinstance(v, tuple) else (v, v, v)
    return Image.fromarray(im)


def dial():
    S = 1024
    im = Image.new('RGB', (S, S), (231, 222, 192))
    d = ImageDraw.Draw(im)
    c, r = S / 2, S / 2
    d.ellipse([c - r * .97, c - r * .97, c + r * .97, c + r * .97], outline=(60, 56, 48), width=5)
    def P(kmh, q):
        a = np.radians(ANG0 - kmh / 80 * SWEEP)      # Winkel gegen +y, positiv = gegen Uhrzeiger
        return c - np.sin(a) * r * q, c - np.cos(a) * r * q
    for v in range(0, 81, 2):
        big = v % 10 == 0
        d.line([P(v, .90), P(v, .74 if big else (.80 if v % 10 == 5 else .83))], fill=(20, 20, 20), width=13 if big else 5)
    f = font(92)
    for v in range(0, 81, 20):
        x, y = P(v, .57)
        d.text((x, y), str(v), fill=(20, 20, 20), font=f, anchor='mm')
    d.text((c, c + r * .30), 'km/h', fill=(20, 20, 20), font=font(60), anchor='mm')
    d.rounded_rectangle([c - 165, c + r * .46, c + 165, c + r * .64], 10, fill=(18, 18, 18))
    d.text((c, c + r * .55), '0 7 4 1 6', fill=(238, 236, 226), font=font(62), anchor='mm')
    return im.resize((512, 512), 1)


ANG0, SWEEP = 125., 250.      # Nadelwinkel bei 0 km/h und Gesamtausschlag bis 80 km/h


def emblem():
    S = 512
    im = Image.new('RGB', (S, S), (214, 212, 204))
    d = ImageDraw.Draw(im)
    d.ellipse([18, 18, S - 18, S - 18], outline=(120, 118, 112), width=14)
    d.ellipse([60, 60, S - 60, S - 60], fill=(228, 226, 218), outline=(150, 148, 140), width=6)
    # fliegende Schwalbe
    k = (58, 60, 64)
    d.polygon([(96, 236), (190, 214), (262, 250), (330, 170), (420, 120), (372, 208), (318, 276), (352, 330), (402, 398), (322, 346), (300, 402), (276, 318), (216, 276)], fill=k)
    d.ellipse([206, 226, 300, 300], fill=k)
    return im.resize((128, 128), 1)


def lights():
    S = 512
    yy, xx = np.mgrid[0:S // 2, 0:S // 2] / (S / 2 - 1) * 2 - 1
    r = np.hypot(xx, yy)
    out = np.zeros((S, S, 4))
    # Scheinwerferglas mit Riffelung
    rib = .5 + .5 * np.sin(xx * 95) * (np.abs(yy) < .95)
    fan = .5 + .5 * np.sin(np.arctan2(xx, yy + 1.7) * 150)
    g = np.where(yy < .25, rib, fan)
    q = np.stack([200 + 35 * g, 206 + 35 * g, 212 + 35 * g, 105 + 95 * g * (r < .97) + 60 * (r > .93)], -1)
    out[:256, :256] = q
    # Blinker: konzentrische Fresnelringe
    ring = .5 + .5 * np.cos(r * 58)
    out[:256, 256:] = np.stack([226 + 29 * ring, 96 + 46 * ring, 4 + 14 * ring, np.full_like(r, 240)], -1)
    # Ruecklicht: Prismenraster
    pr = np.maximum(np.abs(np.sin(xx * 42)), np.abs(np.sin(yy * 42)))
    out[256:, :256] = np.stack([176 + 60 * pr, 10 + 18 * pr, 10 + 16 * pr, np.full_like(r, 245)], -1)
    out[256:, 256:] = (200, 200, 200, 255)
    return Image.fromarray(np.uint8(np.clip(out, 0, 255)), 'RGBA')


def tyre():
    W, H = 512, 256
    v = np.linspace(-1, 1, H)[:, None] * np.ones((1, W))
    u = np.linspace(0, 1, W, endpoint=False)[None] * np.ones((H, 1))
    a = np.abs(v)
    h = .5 * ((a > .60) & (a < .62)) + .5 * ((a > .86) & (a < .88)) + .35 * ((a > .30) & (a < .56)) * (np.sin(u * 2 * np.pi * 16) > 0)
    from scipy.ndimage import gaussian_filter
    h = gaussian_filter(h, 1.2, mode='wrap')
    base = 27 + 7 * h + 1.5 * noise(512, (1, 1), (9, 1))[:H]
    return Image.fromarray(np.uint8(np.clip(np.stack([base, base, base * 1.04], -1), 0, 255))), normal(h, 1.6)


def build(out):
    os.makedirs(out + '/schwalbe', exist_ok=True)
    T = {}
    T['schw_parts'] = (atlas(RGB), 'DXT1', 'DIFFUSE')
    T['schw_parts_s'] = (atlas(SPEC), 'DXT1', 'SPECULAR')
    T['schw_flat_n'] = (flat(32, (128, 128, 255)), 'DXT1', 'NORMAL')
    g = noise(128, (2, 1), (14, 1.5))
    T['schw_chrome'] = (Image.fromarray(np.uint8(np.clip(np.repeat((176 + 2.5 * g)[..., None], 3, -1), 0, 255))), 'DXT1', 'DIFFUSE')
    T['schw_white_s'] = (flat(32, (255, 255, 255)), 'DXT1', 'SPECULAR')
    g = noise(256, (.8, 1), (3, 1), (20, 1.2))
    T['schw_alu'] = (Image.fromarray(np.uint8(np.clip(np.repeat((138 + 5 * g)[..., None], 3, -1), 0, 255))), 'DXT1', 'DIFFUSE')
    T['schw_alu_s'] = (flat(32, (150, 150, 150)), 'DXT1', 'SPECULAR')
    L = noise(256, (1.6, 1), (3.2, .8))
    L = np.tanh(L)
    for n, c in (('schw_leather', (27, 27, 31)), ('schw_leather_w', (214, 206, 186)), ('schw_leather_b', (98, 56, 32))):
        T[n] = (Image.fromarray(np.uint8(np.clip(np.array(c)[None, None] * (1 + .07 * L[..., None]) + 1.5 * L[..., None], 0, 255))), 'DXT1', 'DIFFUSE')
    T['schw_leather_n'] = (normal(L, .30), 'DXT1', 'NORMAL')
    T['schw_leather_s'] = (flat(32, (88, 88, 88)), 'DXT1', 'SPECULAR')
    x = np.arange(256)[None] * np.ones((256, 1))
    rib = np.clip(.5 + .9 * np.sin(x * 2 * np.pi / 16), 0, 1)
    dirt = noise(256, (2, .6), (22, 1))
    m = .72 + .38 * rib + .05 * dirt
    T['schw_mat'] = (Image.fromarray(np.uint8(np.clip(m[..., None] * np.array([98, 84, 74]), 0, 255))), 'DXT1', 'DIFFUSE')
    T['schw_mat_n'] = (normal(rib.repeat(1, 1), 1.0), 'DXT1', 'NORMAL')
    T['schw_dark_s'] = (flat(32, (14, 14, 14)), 'DXT1', 'SPECULAR')
    T['schw_dial'] = (dial(), 'DXT1', 'DIFFUSE')
    T['schw_emblem'] = (emblem(), 'DXT1', 'DIFFUSE')
    T['schw_lights'] = (lights(), 'DXT5', 'DIFFUSE')
    T['schw_glass'] = (Image.new('RGBA', (32, 32), (215, 225, 228, 46)), 'DXT5', 'DIFFUSE')
    T['schw_glass_d'] = (Image.new('RGBA', (32, 32), (24, 26, 28, 170)), 'DXT5', 'DIFFUSE')
    t, n = tyre()
    T['schw_tyre'], T['schw_tyre_n'] = (t, 'DXT1', 'DIFFUSE'), (n, 'DXT1', 'NORMAL')
    T['schw_tyre_s'] = (flat(32, (26, 26, 26)), 'DXT1', 'SPECULAR')
    X = ['<?xml version="1.0" encoding="UTF-8"?>', '<TextureDictionary>']
    for n, (im, fmt, use) in T.items():
        w, h = im.size
        blocks, k, a = [], 0, im
        while True:
            b = io.BytesIO()
            (a.convert('RGBA') if fmt == 'DXT5' else a.convert('RGB').convert('RGBA')).save(b, 'DDS', pixel_format=fmt)
            blocks.append(b.getvalue()[128:])
            if k == 0:
                head = bytearray(b.getvalue()[:128])
            k += 1
            if min(a.size) <= 4:
                break
            a = im.resize((w >> k, h >> k), 1)
        fl = struct.unpack_from('<I', head, 8)[0] | 0x20000
        struct.pack_into('<I', head, 8, fl); struct.pack_into('<I', head, 28, k); struct.pack_into('<I', head, 108, 0x401008)
        struct.pack_into('<I', head, 20, len(blocks[0]))
        open(f'{out}/schwalbe/{n}.dds', 'wb').write(bytes(head) + b''.join(blocks))
        X.append(f' <Item>\n  <Name>{n}</Name>\n  <Unk32 value="128" />\n  <Usage>{use}</Usage>\n  <UsageFlags>UNK24</UsageFlags>\n  <ExtraFlags value="0" />\n  <Width value="{w}" />\n  <Height value="{h}" />\n  <MipLevels value="{k}" />\n  <Format>D3DFMT_{fmt}</Format>\n  <FileName>{n}.dds</FileName>\n </Item>')
        im.save(f'{out}/schwalbe/{n}.png')
    X.append('</TextureDictionary>')
    open(out + '/schwalbe.ytd.xml', 'w').write('\n'.join(X))
    return list(T)


if __name__ == '__main__':
    import sys
    print(len(build(sys.argv[1])))
