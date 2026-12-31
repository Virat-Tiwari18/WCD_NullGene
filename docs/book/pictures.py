"""Collects the pictures of the design document from the untracked shots, small enough for the repository, and draws the clay figure.
   python docs/book/pictures.py   (needs Pillow and numpy; run from the project root after the look_* scenes)"""
import numpy as np
from PIL import Image

J = '.local/shots/journey/'
L = '.local/shots/look/'
OUT = 'docs/book/img/'

def put(name, src, w, box=None):
    im = Image.open(src).convert('RGB')
    if box: im = im.crop([round(b * s) for b, s in zip(box, im.size * 2)])
    im.resize((w, round(w * im.height / im.width)), Image.LANCZOS).save(f'{OUT}{name}.jpg', quality=86)

T = '.local/shots/lesson/'
put('title', T + 'title_plain.jpg', 1920, (0, 0, 1, .9))
put('start', T + '01_title.jpg', 1280)
# the splash screen, the question and the help for new players: tests/look_opening.tscn, tests/look_newcomer.tscn -- journey
N = '.local/shots/newcomer3/'
E = '.local/shots/nc_lesson/'
put('splash', '.local/shots/opening/o_160.png', 1280)
put('ask', '.local/shots/opening/ask.png', 1280)
Q = '.local/shots/quiet1/'                                   # tests/look_quiet.tscn
H = '.local/shots/hands3/'                                   # tests/look_hands.tscn
put('lesson', Q + '3_lesson_words.jpg', 1280)
put('lesson2', H + 'new_lesson_2_how.jpg', 1280)
put('first', E + '0_t_wall.jpg', 1280)
put('pick', H + 'new_island_1.jpg', 1280)
put('guide', N + '1_find.jpg', 1280)
put('guide2', N + '1_cross.jpg', 1280)
# the choices: tests/look_choices.tscn
C = '.local/shots/choices6/'
put('missing', C + 'body_wings.jpg', 1920, (0, 0, .92, .92))
put('table', H + 'new_island_2_how.jpg', 1600)
# making an animal: tests/look_hands.tscn
B = '.local/shots/'                                          # the first two from tests/look_hands.tscn, the others from tests/look_feet.tscn
for n, f in {'bare': 'hands1/03_eye_way', 'face': 'hands1/04_mouth', 'legs': 'hands4/feet_2', 'paint': 'hands4/feet_4'}.items():
    x = .2 if n in ('bare', 'face') else .25
    put(n, B + f + '.png', 860, (x, 0, x + .42, .74))
strip = Image.new('RGB', (1640, 398), '#e9e4da')
for i, n in enumerate(['bare', 'face', 'legs', 'paint']):
    im = Image.open(f'{OUT}{n}.jpg'); strip.paste(im.resize((404, round(404 * im.height / im.width)), Image.LANCZOS), (i * 412, 0))
strip.save(OUT + 'birth.jpg', quality=88)
put('canes', C + 'site_berries_near.jpg', 1280, (0, 0, 1, .93))
put('stones', C + 'site_shelter.jpg', 1280, (.1, .05, .9, .85))
put('warm', C + 'site_warm_near.jpg', 1280, (.05, .05, .95, .95))
put('odd', C + 'odd_2_on.jpg', 1600)
put('eggs', H + 'new_island_4_put_on.jpg', 1280, (.785, .77, 1, .985))
put('push', C + 'across_mouth_1.jpg', 1280, (.05, 0, .95, .92))
put('fall', C + 'body_wings.jpg', 1280, (.3, .16, .7, .86))
put('egg', C + 'goal_wings.jpg', 1280, (.05, 0, .95, .9))
put('empty', C + 'last.jpg', 1280, (.05, 0, .95, .9))
# frames of filmed journeys: tests/look_journey.tscn -- islands=3 live, from=3 islands=2 live, from=4 live cross
for n, f in {'over': 'A/0011', 'feed': 'A/0022', 'hedge': 'A/0049', 'teeth': 'A/0054', 'pack': 'A/0113', 'home': 'B/0107',
             'larder': 'A/0118', 'beach': 'A/0085', 'totem': 'A/0133', 'swim': 'A/0129', 'bird': 'B/0018', 'tail': 'B/0074', 'snow': 'B/0099', 'dusk': 'B/0107'}.items():
    put(n, J + f'film{f}.jpg', 1280, (.07, 0, .93, .86) if n in ('teeth', 'tail') else None)      # without an old sentence at the bottom
put('cross', J + 'film/0223.jpg', 1280, (.05, 0, .95, .9))
put('nest', J + 'ending_nest.jpg', 1280)
put('card', J + 'ending_card.jpg', 1920)
put('globe1', C + 'planet_0.jpg', 900, (.2, 0, .8, 1))
put('globe5', C + 'planet_4.jpg', 900, (.2, 0, .8, 1))
put('coast', L + 'coast.jpg', 1920)
put('fur', L + 'fur.jpg', 1000)
put('night', L + 'night.jpg', 1000)
put('rain', L + 'rain.jpg', 1000)
put('heat', L + 'heat.jpg', 1000)
put('curl30', L + 'curl30.jpg', 1000)
put('curl60', L + 'curl60.jpg', 1000)
put('curl100', L + 'curl100.jpg', 1000)
for i in range(10): put(f'b{i}', L + f'barrier_{i}.jpg', 640)
put('fish', '.local/shots/V/fish_3_3.png', 1000, (.2, .05, .9, .9))
# four animals of the cast and the walk of the generations
cast = Image.open(L + 'cast_star.jpg').convert('RGB')
W, H = cast.width // 4, cast.height // 5
row = Image.new('RGB', (W * 4, H * 2))
for i, (c, r) in enumerate([(0, 0), (2, 0), (3, 0), (0, 1), (1, 1), (0, 2), (1, 2), (0, 4)]): row.paste(cast.crop((c * W, r * H, c * W + W, r * H + H)), (i % 4 * W, i // 4 * H))
row.save(OUT + 'cast.jpg', quality=88)
e = Image.open(J + 'ending.jpg').convert('RGB')
w, h = 480, 270
line = Image.new('RGB', (w * 3, 160))
for i, (c, r) in enumerate([(3, 0), (1, 1), (3, 2)]): line.paste(e.crop((c * w, r * h + 40, c * w + w, r * h + 200)), (i * w, 0))
line.save(OUT + 'line.jpg', quality=90)

# ---- the clay figure: the same balls three times. Apart, melted with the game's own smooth minimum, and with the net that becomes the skin
PAPER, CLAY, DARK, INK = (233, 228, 218), (247, 190, 40), (214, 146, 22), (43, 38, 34)
balls = [(-1.02, .30, .27), (-.72, .10, .33), (-.25, .0, .42), (.28, .0, .40), (.70, .06, .27)]
arms = [((-.45, -.2), (-.62, -.72), .13, .10), ((.38, -.2), (.42, -.72), .13, .10), ((.85, .12), (1.38, .55), .15, .06), ((-1.10, .5), (-1.22, .86), .08, .12), ((-.86, .5), (-.70, .84), .08, .12)]
S = 2
w, h = 760 * S, 520 * S
xs, ys = np.meshgrid(np.linspace(-1.55, 1.75, w), np.linspace(1.15, -1.10, h))
def fields():
    out = [np.hypot(xs - x, ys - y) - r for x, y, r in balls]
    for (ax, ay), (bx, by), ra, rb in arms:
        t = np.clip(((xs - ax) * (bx - ax) + (ys - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
        out.append(np.hypot(xs - ax - t * (bx - ax), ys - ay - t * (by - ay)) - (ra + (rb - ra) * t))
    return out
fs = fields()
px = 3.3 / w
def smooth(k):
    d = fs[0]
    for f in fs[1:]:
        g = np.minimum(d, f)
        d = g - np.maximum(k - np.abs(d - f), 0) ** 2 / (4 * k)
    return d
def paint(d, extra=None):
    im = np.empty((h, w, 3)); im[:] = PAPER
    inside = np.clip(.5 - d / px / S, 0, 1)[..., None]
    gy, gx = np.gradient(d)
    n = np.hypot(gx, gy) + 1e-9
    light = np.clip((-gx * .5 - gy * .85) / n * np.clip(1 + d / .16, 0, 1), -1, 1)[..., None]
    body = np.array(CLAY) * (1 - .16 * np.clip(-light, 0, 1)) + (np.array((255, 236, 170)) - np.array(CLAY)) * .45 * np.clip(light, 0, 1)
    im = im * (1 - inside) + body * inside
    edge = np.clip(1.6 - np.abs(d) / px / S * .75, 0, 1)[..., None]
    im = im * (1 - edge) + np.array(INK) * edge
    if extra is not None: im = extra(im)
    return Image.fromarray(im.clip(0, 255).astype(np.uint8)).resize((w // S, h // S), Image.LANCZOS)
def apart(_):
    im = np.empty((h, w, 3)); im[:] = PAPER
    for f in fs:
        a = np.clip(.5 - f / px / S, 0, 1)[..., None] * .55
        im = im * (1 - a) + np.array(CLAY) * a
    for f in fs:
        e = np.clip(1.4 - np.abs(f) / px / S * .75, 0, 1)[..., None]
        im = im * (1 - e) + np.array(INK) * e
    return im
def net(im):
    from PIL import ImageDraw
    d = smooth(.17)
    p = Image.fromarray(im.clip(0, 255).astype(np.uint8)); dr = ImageDraw.Draw(p)
    c = .075; nx, ny = int(3.3 / c), int(2.25 / c)
    def at(i, j):
        x = min(max(int(i * c / 3.3 * (w - 1)), 0), w - 1); y = min(max(int(j * c / 2.25 * (h - 1)), 0), h - 1)
        return d[y, x]
    for i in range(nx + 1): dr.line([(i * c / 3.3 * w, 0), (i * c / 3.3 * w, h)], fill=(205, 197, 184), width=S)
    for j in range(ny + 1): dr.line([(0, j * c / 2.25 * h), (w, j * c / 2.25 * h)], fill=(205, 197, 184), width=S)
    # one point in every cell the edge runs through, as the dual net does it
    pt = {}
    for i in range(nx):
        for j in range(ny):
            q = [(0, 0), (1, 0), (1, 1), (0, 1)]; hits = []
            for a in range(4):
                A, B = q[a], q[(a + 1) % 4]; u, v = at(i + A[0], j + A[1]), at(i + B[0], j + B[1])
                if (u < 0) != (v < 0):
                    t = u / (u - v); hits.append((i + A[0] + t * (B[0] - A[0]), j + A[1] + t * (B[1] - A[1])))
            if hits: pt[i, j] = tuple(sum(z) / len(hits) for z in zip(*hits))
    P = lambda q: (q[0] * c / 3.3 * w, q[1] * c / 2.25 * h)
    for (i, j), q in pt.items():
        for o, e0, e1 in (((1, 0), (1, 0), (1, 1)), ((0, 1), (0, 1), (1, 1))):
            k = (i + o[0], j + o[1])
            if k in pt and (at(i + e0[0], j + e0[1]) < 0) != (at(i + e1[0], j + e1[1]) < 0): dr.line([P(q), P(pt[k])], fill=INK, width=3 * S)
    for q in pt.values():
        x, y = P(q); dr.ellipse([x - 4 * S, y - 4 * S, x + 4 * S, y + 4 * S], fill=(212, 67, 47))
    return np.array(p).astype(float)
paint(smooth(.17), apart).save(OUT + 'clay1.png')
paint(smooth(.17)).save(OUT + 'clay2.png')
im = paint(np.full((h, w), 9.0), net); im.save(OUT + 'clay3.png')
