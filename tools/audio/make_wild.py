"""Makes every sound of the leader version that is not a voice, by synthesis. Nothing is downloaded.

    python tools/audio/make_wild.py            writes assets/audio/wild/*.wav (22050 Hz, mono, 16 bit) and prints what each one measures

Deterministic: every sound has its own seeded noise. Beds (wind, storm, night, hum, sea, rain) end where they begin, so they loop.
"""
import os
import wave
import zlib

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "wild")


def rng(name):
    return np.random.default_rng(zlib.crc32(name.encode()))


def t_of(seconds):
    return np.arange(int(seconds * SR)) / SR


def band(x, lo=0.0, hi=SR / 2, order=4):
    """A smooth band pass made in the spectrum (no phase shift, no ringing worth hearing)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1.0 / np.sqrt(1.0 + (f / max(hi, 1.0)) ** (2 * order))
    if lo > 0:
        g *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 0.5)) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def noise(name, seconds, lo=0.0, hi=SR / 2, order=4):
    x = rng(name).uniform(-1, 1, int(seconds * SR))
    x = band(x, lo, hi, order)
    return x / (np.abs(x).max() + 1e-9)


def env(n, attack, decay, hold=0.0):
    """Soft rise (raised cosine), a flat part, then an exponential fall with a time constant."""
    t = np.arange(n) / SR
    up = np.where(t < attack, 0.5 - 0.5 * np.cos(np.pi * np.clip(t / attack, 0, 1)), 1.0)
    down = np.exp(-np.clip(t - attack - hold, 0, None) / decay)
    return up * down


def sweep(seconds, f0, f1, curve=1.0):
    """A sine whose pitch goes from f0 to f1."""
    t = t_of(seconds)
    f = f0 + (f1 - f0) * (t / seconds) ** curve
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def place(out, x, at, gain=1.0):
    i = int(at * SR)
    n = min(len(x), len(out) - i)
    if n > 0:
        out[i:i + n] += x[:n] * gain


def loop(x, fade):
    """Folds the tail into the head so the end runs into the beginning."""
    n = int(fade * SR)
    body = x[:-n].copy()
    k = np.linspace(0, np.pi / 2, n)
    body[:n] = body[:n] * np.sin(k) + x[-n:] * np.cos(k)
    return body


def save(name, x, peak, fade_out=0.008, looped=False):
    x = x - x.mean()
    x = band(x, 30.0, 6500.0) if not looped else x
    if not looped:
        n = int(fade_out * SR)
        x[-n:] *= np.linspace(1, 0, n)
        a = int(0.002 * SR)
        x[:a] *= np.linspace(0, 1, a)
    x = x / (np.abs(x).max() + 1e-9) * peak
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(np.round(x * 32767).astype("<i2").tobytes())
    mag = np.abs(np.fft.rfft(x))
    f = np.fft.rfftfreq(len(x), 1 / SR)
    print("%-10s %5.2f s  peak %.2f  rms %.3f  centroid %5.0f Hz" % (
        name, len(x) / SR, np.abs(x).max(), np.sqrt((x * x).mean()), (mag * f).sum() / mag.sum()))


def mallet(f, seconds, partials, attack=0.006):
    """A struck bar: partials as (ratio, loudness, decay seconds)."""
    t = t_of(seconds)
    x = sum(a * np.sin(2 * np.pi * f * r * t) * env(len(t), attack, d) for r, a, d in partials)
    return x


def kalimba(f, seconds=1.6):
    return mallet(f, seconds, [(1.0, 1.0, 0.45), (2.0, 0.10, 0.20), (5.4, 0.12, 0.05), (8.9, 0.03, 0.02)])


def marimba(f, seconds=1.8):
    return mallet(f, seconds, [(1.0, 1.0, 0.55), (3.9, 0.14, 0.09), (9.2, 0.03, 0.03)], 0.012)


def splash():
    x = noise("splash", 0.6, 300, 3200) * env(int(0.6 * SR), 0.01, 0.12)
    r = rng("splash-drops")
    for _ in range(14):
        f = r.uniform(500, 1500)
        d = sweep(0.05, f, f * 1.7) * env(int(0.05 * SR), 0.004, 0.015)
        place(x, d, r.uniform(0.04, 0.45), r.uniform(0.15, 0.4))
    place(x, sweep(0.18, 220, 90) * env(int(0.18 * SR), 0.008, 0.07), 0.0, 0.8)
    return x


def chew():
    x = np.zeros(int(0.34 * SR))
    for k, at in enumerate([0.0, 0.14]):
        c = noise("chew%d" % k, 0.09, 350, 2200) * env(int(0.09 * SR), 0.006, 0.022)
        r = rng("chew-grain%d" % k)
        c *= np.repeat(r.uniform(0.2, 1.0, len(c) // 90 + 1), 90)[:len(c)]
        place(x, band(c, 200, 2500), at, 1.0 - 0.2 * k)
        place(x, sweep(0.07, 190, 120) * env(int(0.07 * SR), 0.006, 0.025), at, 0.5)
    return x


def pop():
    x = sweep(0.14, 330, 900, 0.6) * env(int(0.14 * SR), 0.004, 0.035)
    x += noise("pop", 0.14, 900, 3000) * env(int(0.14 * SR), 0.002, 0.006) * 0.25
    return x


def knock(name, f, seconds=0.22):
    n = int(seconds * SR)
    x = mallet(f, seconds, [(1.0, 1.0, 0.035), (1.73, 0.6, 0.022), (2.61, 0.3, 0.012)], 0.002)
    return x + noise(name, seconds, 400, 2600) * env(n, 0.002, 0.012) * 0.6


def thorn(name, seconds, cracks, spread):
    x = noise(name, seconds, 900, 4200) * env(int(seconds * SR), 0.02, seconds * 0.3) * 0.25
    r = rng(name + "-cracks")
    for _ in range(cracks):
        f = r.uniform(900, 2400)
        c = (noise(name + "c", 0.02, f * 0.6, f * 1.6) * env(int(0.02 * SR), 0.0008, 0.004))
        place(x, c, r.uniform(0.0, spread), r.uniform(0.4, 1.0))
    return x


def snap():
    x = np.zeros(int(0.3 * SR))
    place(x, knock("snap-a", 420, 0.1), 0.0, 1.0)
    place(x, knock("snap-b", 640, 0.1), 0.035, 0.9)
    place(x, sweep(0.2, 130, 60) * env(int(0.2 * SR), 0.004, 0.06), 0.02, 0.8)
    return x


def bite():
    x = noise("bite", 0.14, 500, 2600) * env(int(0.14 * SR), 0.004, 0.025)
    x += sweep(0.14, 260, 80) * env(int(0.14 * SR), 0.005, 0.04)
    return x


def whoosh():
    n = int(0.32 * SR)
    t = t_of(0.32)
    lo = noise("whoosh-lo", 0.32, 200, 800)
    hi = noise("whoosh-hi", 0.32, 700, 2400)
    k = t / 0.32
    return (lo * (1 - k) + hi * k) * np.sin(np.pi * k) ** 2 + 0 * np.zeros(n)


def thud():
    x = sweep(0.26, 140, 48, 0.5) * env(int(0.26 * SR), 0.005, 0.06)
    return x + noise("thud", 0.26, 80, 700) * env(int(0.26 * SR), 0.004, 0.035) * 0.55


def puff():
    n = int(0.55 * SR)
    return noise("puff", 0.55, 180, 1500) * env(n, 0.05, 0.14) + sweep(0.55, 130, 90) * env(n, 0.04, 0.12) * 0.35


def zap():
    t = t_of(0.35)
    x = np.sign(np.sin(2 * np.pi * 110 * t)) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 37 * t)))
    x = band(x + noise("zap", 0.35, 1200, 4000) * 0.6, 100, 3200)
    return x * env(len(x), 0.006, 0.09, 0.08)


def bubble():
    x = np.zeros(int(0.6 * SR))
    r = rng("bubble")
    at = 0.0
    while at < 0.48:
        f = r.uniform(180, 420)
        place(x, sweep(0.08, f, f * 2.1) * env(int(0.08 * SR), 0.01, 0.025), at, r.uniform(0.5, 1.0))
        at += r.uniform(0.05, 0.09)
    return x


def plink():
    x = np.zeros(int(0.9 * SR))
    place(x, kalimba(880.0, 0.6), 0.0, 0.8)
    place(x, kalimba(1318.5, 0.7), 0.09, 0.7)
    return x


def nest():
    """Wet clay being pushed up into a wall: a slow rising rumble with a few squelches and a knock at the end."""
    n = int(0.75 * SR)
    k = t_of(0.75) / 0.75
    x = noise("nest", 0.75, 90, 650) * np.sin(np.pi * np.clip(k, 0, 1)) ** 1.5 * 0.7
    x += sweep(0.75, 70, 190) * np.sin(np.pi * k) ** 2 * 0.5
    r = rng("nest-squelch")
    for i in range(6):
        f = r.uniform(220, 520)
        place(x, sweep(0.07, f, f * 0.55) * env(int(0.07 * SR), 0.012, 0.02), 0.08 + 0.09 * i, 0.4)
    place(x, knock("nest-knock", 230, 0.14), 0.6, 0.7)
    return x[:n]


def egg():
    x = np.zeros(int(0.4 * SR))
    r = rng("egg")
    for i, at in enumerate([0.0, 0.05, 0.085, 0.19]):
        f = r.uniform(1100, 2200)
        place(x, noise("egg%d" % i, 0.03, f * 0.7, f * 1.5) * env(int(0.03 * SR), 0.001, 0.006), at, [0.6, 0.8, 0.5, 1.0][i])
    place(x, knock("egg-shell", 760, 0.1), 0.19, 0.6)
    return x


def bird():
    """The big bird: a hoarse falling cry, twice."""
    x = np.zeros(int(1.15 * SR))
    for k, (at, length, f) in enumerate([(0.0, 0.42, 1250), (0.5, 0.6, 1100)]):
        t = t_of(length)
        u = t / length
        freq = f * (1.0 + 0.18 * np.sin(np.pi * np.clip(u * 2.2, 0, 1)) - 0.42 * u) * (1 + 0.035 * np.sin(2 * np.pi * 31 * t))
        ph = 2 * np.pi * np.cumsum(freq) / SR
        c = np.sin(ph) + 0.55 * np.sin(2 * ph) + 0.28 * np.sin(3 * ph)
        c = c * (1 + 0.45 * np.sin(2 * np.pi * 63 * t)) + noise("bird%d" % k, length, 900, 3200) * 0.6
        place(x, band(c, 500, 3400) * env(len(t), 0.03, 0.22, length * 0.45) * np.clip((length - t) / 0.08, 0, 1), at, 1.0 - 0.15 * k)
    return x


def echo():
    x = np.zeros(int(1.3 * SR))
    for k in range(4):
        p = sweep(0.22, 1150, 1250) * env(int(0.22 * SR), 0.008, 0.06)
        place(x, band(p, 0, 3000 - 600 * k), 0.24 * k, 0.55 ** k)
    return x


def sizzle():
    x = noise("sizzle", 0.4, 1800, 4200) * env(int(0.4 * SR), 0.03, 0.12)
    r = rng("sizzle-grain")
    return x * np.repeat(r.uniform(0.15, 1.0, len(x) // 110 + 1), 110)[:len(x)]


def win():
    x = np.zeros(int(2.6 * SR))
    for i, f in enumerate([523.25, 587.33, 659.25, 783.99, 880.0, 1046.5]):
        place(x, kalimba(f, 1.4), 0.14 * i, 0.55)
    for f in [261.63, 392.0, 523.25, 659.25]:
        place(x, marimba(f, 1.8), 0.85, 0.35)
    return x


def wind():
    s = 9.0
    t = t_of(s)
    low = noise("wind-low", s, 120, 450, 2)
    mid = noise("wind-mid", s, 380, 1100, 2)
    a = 0.65 + 0.35 * np.sin(2 * np.pi * t / 4.1) * np.sin(2 * np.pi * t / 2.3 + 1.0)
    b = np.clip(0.3 + 0.7 * np.sin(2 * np.pi * t / 3.3 + 2.0), 0, 1)
    return loop(low * a + mid * b * 0.45, 1.0)


def storm():
    s = 8.0
    t = t_of(s)
    roar = noise("storm-low", s, 70, 380, 2)
    hiss = noise("storm-hiss", s, 900, 3000, 2)
    howl = noise("storm-howl", s, 520, 640, 6)
    gust = 0.7 + 0.3 * np.sin(2 * np.pi * t / 2.7) * np.sin(2 * np.pi * t / 1.6 + 0.6)
    return loop(roar * 0.9 + hiss * 0.3 * gust ** 2 + howl * 0.35 * np.clip(np.sin(2 * np.pi * t / 3.8), 0, 1), 1.0)


def night():
    """A quiet floor with a few soft wooden clicks, insects of clay. The owl is a Voice."""
    s = 12.0
    x = noise("night-floor", s, 150, 600, 2) * 0.05
    r = rng("night-clicks")
    at = 0.3
    while at < s - 0.6:
        f = r.uniform(1500, 2600)
        g = r.uniform(0.25, 0.8)
        for k in range(int(r.integers(1, 5))):
            place(x, mallet(f, 0.05, [(1.0, 1.0, 0.009)], 0.002), at + 0.075 * k, g * 0.85 ** k)
        at += r.uniform(0.5, 1.7)
    return loop(x, 0.5)


def hum():
    """The stare: two low tones that beat against each other. Every frequency fits the loop a whole number of times."""
    s = 4.0
    t = t_of(s)
    x = np.zeros(len(t))
    for f, a in [(73.0, 1.0), (74.5, 0.8), (146.25, 0.4), (219.5, 0.25), (311.0, 0.10)]:
        x += a * np.sin(2 * np.pi * f * t)
    return x * (0.85 + 0.15 * np.sin(2 * np.pi * 0.75 * t))


def pulse():
    """One heartbeat, two soft thumps. The overtone and the felt are what a small speaker can carry at all.
    Silent from 0.52 s on, so the next beat of a fast heart cuts nothing off."""
    s = 0.7
    x = np.zeros(int(s * SR))
    for at, g in [(0.0, 1.0), (0.22, 10 ** (-4 / 20))]:
        n = int(0.40 * SR)
        e = env(n, 0.014, 0.16 if at == 0.0 else 0.11)
        low = sweep(0.40, 52, 38, 0.6)
        high = sweep(0.40, 104, 76, 0.6) * env(n, 0.014, 0.08) * 0.7
        felt = noise("pulse%d" % int(at * 100), 0.40, 45, 200) * env(n, 0.008, 0.03) * 0.3
        place(x, low * e + high + felt, at, g)
    t = t_of(s)
    return x * np.where(t < 0.40, 1.0, 0.5 + 0.5 * np.cos(np.pi * np.clip((t - 0.40) / 0.12, 0, 1)))


def rolled(x):
    """A signal that already runs round: start it where the seam is quietest."""
    step = np.abs(x - np.roll(x, 1))
    w = int(0.01 * SR)
    loud = np.fft.irfft(np.fft.rfft(x * x) * np.fft.rfft(np.ones(w) / w, len(x)), len(x))
    score = np.where(step < 0.0015 * np.abs(x).max(), loud, np.inf)
    return np.roll(x, -int(np.argmin(score)))


def sea():
    """Two swells that overlap, each with a quiet hiss as it runs out over the sand."""
    s = 11.0
    t = t_of(s)
    x = noise("sea-floor", s, 150, 500, 2) * 0.10
    for name, at, gain, rise, fall in [("a", 2.2, 1.0, 1.5, 1.7), ("b", 7.4, 0.75, 1.2, 1.5)]:
        u = (t - at + s / 2) % s - s / 2                       # seconds from the crest, round the loop
        swell = np.where(u < 0, np.exp(-(u / rise) ** 2), np.exp(-(u / fall) ** 2))
        hiss = np.where(u < 0.4, np.exp(-((u - 0.4) / 0.35) ** 2), np.exp(-((u - 0.4) / 1.3) ** 2))
        x += noise("sea-low-" + name, s, 150, 700, 2) * swell * gain
        x += noise("sea-mid-" + name, s, 500, 1400, 3) * swell ** 2 * gain * 0.45
        x += noise("sea-hiss-" + name, s, 1100, 1800, 3) * hiss * gain * 0.22
    return rolled(x)


def rain():
    """Soft rain on clay: a very low wash and about ninety damp taps a second."""
    s = 7.0
    n = int(s * SR)
    x = noise("rain-wash", s, 900, 5000, 3) * 0.07
    r = rng("rain-taps")
    for _ in range(int(90 * s)):
        length = r.uniform(0.003, 0.009)
        f = r.uniform(500, 1800)
        m = int(length * SR)
        k = np.arange(m) / m
        tap = np.sin(2 * np.pi * f * np.arange(m) / SR + r.uniform(0, 6.28)) * np.sin(np.pi * k ** 0.45) ** 2 * np.exp(-2.2 * k)
        i = int(r.integers(0, n))
        x[(i + np.arange(m)) % n] += tap * r.uniform(0.12, 0.55) ** 1.0
    return rolled(band(x, 400, 5200, 3))


def fish():
    """Something very big, very far down: a low moan through two throats, like a heavy door on a ship."""
    s = 2.6
    t = t_of(s)
    u = t / s
    f = 70 - 25 * u ** 0.8 + 2.2 * np.sin(2 * np.pi * 3.1 * t) * np.clip(u * 2.5, 0, 1)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(k * ph) / k ** 0.8 for k in range(1, 22))
    x *= 1 + 0.12 * band(rng("fish-creak").uniform(-1, 1, len(t)), 4, 22) / 0.04
    hz = np.fft.rfftfreq(len(x), 1 / SR)
    throat = 0.16 + 1.0 / (1 + ((hz - 190) / 60) ** 2) + 0.7 / (1 + ((hz - 560) / 90) ** 2)
    x = np.fft.irfft(np.fft.rfft(x) * throat / (1 + (hz / 1100) ** 4), len(x))
    e = np.sin(np.pi / 2 * np.clip(t / 0.5, 0, 1)) ** 2 * np.clip((s - t) / 1.1, 0, 1) ** 1.6
    return x * e


def gulp():
    """A rush of water, one enormous swallow, and what falls back."""
    s = 1.3
    x = np.zeros(int(s * SR))
    k = t_of(0.55) / 0.55
    place(x, noise("gulp-rush", 0.55, 150, 1400, 3) * np.sin(np.pi * k ** 1.3) ** 2, 0.0, 0.55)
    n = int(0.42 * SR)
    place(x, (sweep(0.42, 90, 40, 0.7) + sweep(0.42, 180, 80, 0.7) * 0.45) * env(n, 0.04, 0.11), 0.36, 1.0)
    place(x, noise("gulp-throat", 0.2, 120, 600) * env(int(0.2 * SR), 0.02, 0.05), 0.38, 0.4)
    r = rng("gulp-drops")
    for i in range(16):
        f = r.uniform(420, 1300)
        place(x, sweep(0.05, f, f * 1.6) * env(int(0.05 * SR), 0.005, 0.014), r.uniform(0.7, 1.2), r.uniform(0.08, 0.22))
    return x


def shell():
    """A small dry crack: a mussel giving in."""
    x = np.zeros(int(0.18 * SR))
    for i, (at, g) in enumerate([(0.0, 1.0), (0.028, 0.55), (0.05, 0.3)]):
        place(x, noise("shell%d" % i, 0.05, 1200, 3800) * env(int(0.05 * SR), 0.0012, 0.007), at, g)
    place(x, mallet(820.0, 0.1, [(1.0, 1.0, 0.018), (1.7, 0.4, 0.01)], 0.002), 0.0, 0.45)
    return x


if __name__ == "__main__":
    for name, x, peak in [
        ("splash", splash(), 0.7), ("chew", chew(), 0.6), ("pop", pop(), 0.55), ("stone", knock("stone", 310), 0.7),
        ("thorn", thorn("thorn", 0.3, 9, 0.22), 0.55), ("gap", thorn("gap", 0.7, 30, 0.45), 0.7), ("snap", snap(), 0.8), ("bite", bite(), 0.7),
        ("whoosh", whoosh(), 0.45), ("thud", thud(), 0.75), ("puff", puff(), 0.6), ("zap", zap(), 0.55), ("bubble", bubble(), 0.55),
        ("plink", plink(), 0.55), ("nest", nest(), 0.7), ("egg", egg(), 0.65), ("bird", bird(), 0.75), ("echo", echo(), 0.55),
        ("sizzle", sizzle(), 0.35), ("win", win(), 0.75), ("pulse", pulse(), 0.7), ("fish", fish(), 0.7), ("gulp", gulp(), 0.75), ("shell", shell(), 0.55), ("kalimba", kalimba(523.25), 0.6), ("marimba", marimba(261.63), 0.6)]:
        save(name, x, peak, 0.03)
    for name, x, peak in [("wind", wind(), 0.55), ("storm", storm(), 0.7), ("night", night(), 0.45), ("hum", hum(), 0.55), ("sea", sea(), 0.5), ("rain", rain(), 0.4)]:
        save(name, x, peak, looped=True)
