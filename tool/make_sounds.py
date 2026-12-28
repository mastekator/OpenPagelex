#!/usr/bin/env python3
"""Every sound of OpenPagelex is computed here from sine waves and noise. No samples, no recordings, no third-party material.

python3 tool/make_sounds.py            writes assets/sounds/<set>/<sound>.wav and prints what was measured
python3 tool/make_sounds.py voice.wav  also measures a recording of the voice, to compare loudness

Needs only the standard library. The noise has a fixed seed, so the files are the same on every run.
"""
import array, math, multiprocessing, os, random, sys, wave

RATE = 44100
TAU = 2 * math.pi
SOUNDS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'sounds')

# Loudness of each sound, dB, by the loudest 200 ms after the filters in phone_loudness().
# The system voice reads a word at -15 to -18 on the same scale, so every sound stays below it.
LEVEL = {'correct-1': -23, 'correct-2': -23, 'correct-3': -23, 'typo': -25, 'mistake': -25, 'skip': -29, 'drops': -24, 'finish': -20, 'gather': -27}

# "gather": small drops join one after another into the big blot. When each one joins, seconds from the first; the last one closes the shape.
# It fits both scenes: 7 drops in 0.29 s at the app start, 5 drops in 0.30 s for "more new cards"
JOIN = (0, 0.075, 0.150, 0.215, 0.285)


def silence(seconds):
    return [0.0] * int(seconds * RATE)


def add(out, start, sound, gain=1.0):
    i = int(start * RATE)
    if len(out) < i + len(sound):
        out.extend([0.0] * (i + len(sound) - len(out)))
    for n, v in enumerate(sound):
        out[i + n] += v * gain


def note(semitones, base=587.33):
    return base * 2 ** (semitones / 12)


def noise(length, fade, low, high, seed=1):
    """A short hiss between two frequencies: a drop hits the water, a mallet touches the wood."""
    rnd, out, a, b = random.Random(seed), [], 0.0, 0.0
    ka, kb = 1 - math.exp(-TAU * high / RATE), 1 - math.exp(-TAU * low / RATE)
    for n in range(int(length * RATE)):
        t = n / RATE
        a += (rnd.uniform(-1, 1) - a) * ka
        b += (a - b) * kb
        out.append((a - b) * min(1, t / 0.0006) * math.exp(-t / fade))
    return out


def room(x, wet, ring, dull):
    """A small space around the sound: echoes that follow each other too fast to be heard one by one. ring: seconds to -60 dB."""
    x = x + silence(ring)
    total = [0.0] * len(x)
    for ms in (13.1, 16.7, 19.9, 23.3):
        size = int(ms / 1000 * RATE)
        line, back, low = [0.0] * size, 10 ** (-3 * ms / 1000 / ring), 0.0
        for n, v in enumerate(x):
            y = line[n % size]
            low += (y - low) * dull
            line[n % size] = v + low * back
            total[n] += y / 4
    for ms in (4.7, 1.9):  # blurs the echoes
        size = int(ms / 1000 * RATE)
        line = [0.0] * size
        for n, v in enumerate(total):
            y = line[n % size]
            line[n % size] = v + y * 0.6
            total[n] = y - line[n % size] * 0.6
    return [a + b * wet for a, b in zip(x, total)]


# --- Set 1, "drops": thick ink, not water. Water clicks, rings above 1 kHz and echoes. Recordings of thick liquids (measured, not
# used) do the opposite: most of the energy is low, the sound swells, then closes at once, with no click, ring or echo.
# Pitches are not from a scale: with a scale it turns into a melody.


def glob(f, rise=0.6, fade=0.06, attack=0.009, wet=0.5, seed=1):
    """One lump of ink: a heavy bubble that opens slowly. rise < 0: it sinks.
    A phone speaker cannot play the low tone itself, the two overtones carry its weight."""
    out, phase = [], 0.0
    for n in range(int(fade * 2.4 * RATE)):
        t = n / RATE
        k = min(1, t / (fade * 1.5))
        phase += TAU * f * (1 + rise * k * k) / RATE  # the skin holds first, then gives way
        body = math.sin(phase) + 0.5 * (1 - 0.5 * k) * math.sin(2 * phase + 0.6) + 0.22 * (1 - k) * math.sin(3 * phase + 1.1)
        swell = math.sin(min(1, t / attack) * math.pi / 2) ** 2
        out.append(body * swell * math.exp(-(t / fade) ** 2) * (1 - 0.22 * math.sin(TAU * 34 * t) ** 2))  # it is lumpy
    add(out, 0, noise(0.05, 0.012, 250, 1100, seed), wet)  # a dull smack instead of a click
    return out


THICK = 1.45  # how much lower and slower than the pitches written below. Two densities were compared by ear, this one was chosen


def drops_set():
    def lump(f, rise=0.6, fade=0.06, **more):
        return glob(f / THICK, rise, fade * THICK ** 0.8, **more)

    def correct(f, seed):  # "glop!": a lump comes off, the thread behind it snaps
        out = lump(f, 0.75, 0.062, seed=seed)
        add(out, 0.105, lump(f * 1.75, 0.45, 0.026, attack=0.005, wet=0.2, seed=seed + 1), 0.36)
        return out

    typo = lump(370, 0.35, 0.055, seed=5)
    add(typo, 0.26, lump(640, 0.45, 0.028, attack=0.005, wet=0.2, seed=6), 0.36)  # the drop that jumped out

    mistake = lump(330, -0.3, 0.095, attack=0.016, wet=0.3, seed=7)  # sinks, then a smaller one comes up
    add(mistake, 0.40, lump(300, 0.35, 0.055, attack=0.012, wet=0.2, seed=8), 0.45)

    drops = silence(0.01)
    for i, f in enumerate((370, 460, 405, 540)):
        add(drops, i * 0.13, lump(f, 0.5, 0.045, seed=10 + i), 0.8 + 0.07 * i)

    finish = [v * 0.5 for v in noise(0.45, 0.10, 250, 1300, 20)]  # a heavy splash, lumps climbing up, three big ones at the end
    rnd = random.Random(8)
    for i in range(11):
        k = i / 10
        add(finish, 0.02 + 0.50 * k ** 1.1 + rnd.uniform(0, 0.018), lump((300 + 380 * k) * rnd.uniform(0.86, 1.16), 0.6, rnd.uniform(0.028, 0.045), wet=0.3, seed=30 + i), rnd.uniform(0.4, 0.75))
    for at, f, g in ((0.60, 410, 0.95), (0.74, 530, 1.0), (0.91, 700, 0.8)):
        add(finish, at, lump(f, 0.75, 0.065, seed=int(f)), g)
    gather = []  # the opposite of "drops": they join, nothing falls. Every lump is bigger, lower and louder than the one before, the last is round and closes the shape
    for i, (at, f, fade, g) in enumerate(zip(JOIN, (780, 660, 560, 480), (0.019, 0.022, 0.026, 0.030), (0.24, 0.32, 0.40, 0.50))):
        add(gather, at, lump(f, 0.35, fade, attack=0.006, wet=0.12, seed=40 + i), g)
    add(gather, JOIN[4], lump(400, 0.5, 0.090, attack=0.014, wet=0.25, seed=44))
    return {'gather': gather, 'correct-1': correct(430, 1), 'correct-2': correct(480, 2), 'correct-3': correct(390, 3), 'typo': typo, 'mistake': mistake,
            'skip': lump(320, 0.12, 0.042, attack=0.012, wet=0.2, seed=9), 'drops': drops, 'finish': finish}


# --- Set 2, "notes": wooden bars struck with a soft mallet. Tones of one chord, rolled


def bar(f, fade=0.16, hit=1.0, seed=1):
    """hit: how hard. A harder hit is brighter, not only louder. Overtones of a tuned wooden bar are 4 and 9.9 times higher and die first."""
    out, tones = [], ((1, 1.0, fade), (1.0035, 0.35, fade * 1.2), (3.98, 0.26 * hit, fade * 0.24), (9.9, 0.09 * hit * hit, fade * 0.07))
    for n in range(int(fade * 7 * RATE)):
        t = n / RATE
        out.append(min(1, t / 0.0025) * sum(g * math.sin(TAU * f * k * t) * math.exp(-t / d) for k, g, d in tones if f * k < 12000))
    add(out, 0, noise(0.03, 0.005, 500, 2600, seed), 0.55 * hit)  # the mallet
    return [v * hit for v in out]


def notes_set():
    wood = lambda x, wet=0.32, ring=0.38: room(x, wet, ring, 0.35)

    def correct(order, seed):  # the chord D F# A in a quick roll: two light touches lead to the third note
        out = silence(0.01)
        for i, (at, s, hit) in enumerate(zip((0, 0.041, 0.093), order, (0.42, 0.55, 1))):
            add(out, at, bar(note(s), (0.06, 0.07, 0.15)[i], hit, seed + i))
        return wood(out)

    typo = silence(0.01)
    add(typo, 0, bar(note(-5), 0.13, 0.6))
    add(typo, 0.26, bar(note(7), 0.05, 0.3, 2))

    mistake = silence(0.01)  # one low bar, muffled by a hand, then the next one up, barely touched
    add(mistake, 0, bar(note(-8), 0.10, 0.5))
    add(mistake, 0.40, bar(note(-5), 0.08, 0.26, 2))

    drops = silence(0.01)
    for i, s in enumerate((-8, -5, -3, 2)):
        add(drops, i * 0.13, bar(note(s), 0.09, 0.62 + 0.1 * i, i))

    finish = silence(0.01)  # the roll goes up twice and opens into the whole chord
    for i, (at, s, hit, fade) in enumerate(((0, -5, .5, .08), (.052, 0, .55, .08), (.108, 4, .75, .11), (.226, 2, .5, .08), (.274, 7, .6, .09), (.33, 9, .8, .12),
                                            (.462, 0, .6, .2), (.478, 4, .5, .2), (.497, 7, .65, .22), (.52, 12, 1, .24), (.66, 16, .42, .14))):
        add(finish, at, bar(note(s), fade, hit, i))
    gather = silence(0.01)  # tones from above and below close in on the home tone; it comes with its lower octave, so many become one
    for i, (at, s, hit) in enumerate(zip(JOIN, (7, -5, 4, 2), (0.26, 0.30, 0.34, 0.38))):
        add(gather, at, bar(note(s), 0.045, hit, 40 + i))
    add(gather, JOIN[4], bar(note(0), 0.075, 0.62, 44))
    add(gather, JOIN[4], bar(note(-12), 0.075, 0.22, 45))
    return {'gather': wood(gather, 0.25, 0.26), 'correct-1': correct((-5, 0, 4), 1), 'correct-2': correct((-3, 2, 5), 4), 'correct-3': correct((0, -5, 4), 7), 'typo': wood(typo), 'mistake': wood(mistake, 0.25, 0.3),
            'skip': wood(bar(note(-8), 0.045, 0.35), 0.2, 0.2), 'drops': wood(drops), 'finish': wood(finish, 0.4, 0.55)}


# --- Loudness, checks and files


def biquad(x, b, a):
    y, x1, x2, y1, y2 = [], 0.0, 0.0, 0.0, 0.0
    for v in x:
        w = b[0] * v + b[1] * x1 + b[2] * x2 - a[0] * y1 - a[1] * y2
        x2, x1, y2, y1 = x1, v, y1, w
        y.append(w)
    return y


def high_pass(x, f, rate):
    w, q = TAU * f / rate, 0.7071
    c, s = math.cos(w), math.sin(w) / (2 * q)
    return biquad(x, [(1 + c) / 2 / (1 + s), -(1 + c) / (1 + s), (1 + c) / 2 / (1 + s)], [-2 * c / (1 + s), (1 - s) / (1 + s)])


def high_shelf(x, f, gain, rate):
    w, g = TAU * f / rate, 10 ** (gain / 40)
    c, s = math.cos(w), math.sin(w) / 2 * math.sqrt(2)
    r = 2 * math.sqrt(g) * s
    a0 = (g + 1) - (g - 1) * c + r
    return biquad(x, [g * ((g + 1) + (g - 1) * c + r) / a0, -2 * g * ((g - 1) + (g + 1) * c) / a0, g * ((g + 1) + (g - 1) * c - r) / a0],
                  [2 * ((g - 1) - (g + 1) * c) / a0, ((g + 1) - (g - 1) * c - r) / a0])


def phone_loudness(x, rate=RATE):
    """The loudest 200 ms, dB. The ear hears highs better, a phone speaker hardly plays anything below 400 Hz."""
    y = high_shelf(high_pass(x, 400, rate), 1500, 4, rate)
    size = int(0.2 * rate)
    y += [0.0] * max(0, size - len(y))
    total = best = sum(v * v for v in y[:size])
    for n in range(size, len(y)):
        total += y[n] * y[n] - y[n - size] * y[n - size]
        best = max(best, total)
    return 10 * math.log10(best / size + 1e-12)


def finish_file(x, level):
    fade = int(0.03 * RATE)
    quiet = max(map(abs, x)) * 0.01  # -40 dB, not heard any more
    last = max(n for n, v in enumerate(x) if abs(v) > quiet)
    x = x[:last + fade]
    for n in range(min(fade, len(x))):  # ends in silence, so there is no click
        x[-1 - n] *= n / fade
    k = 10 ** ((level - phone_loudness(x)) / 20)
    return [v * k for v in x]


def save(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, 'wb') as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
        f.writeframes(array.array('h', (round(v * 32767) for v in x)).tobytes())


SETS = {'drops': drops_set, 'notes': notes_set}


def render(name):
    lines = []
    for sound, x in SETS[name]().items():
        x, path = finish_file(x, LEVEL[sound]), os.path.join(SOUNDS, name, sound + '.wav')
        peak = max(map(abs, x))
        start = next(n for n, v in enumerate(x) if abs(v) > peak * 0.3) / RATE * 1000
        save(path, x)
        lines.append(f'{name + "/" + sound:20}{len(x) / RATE * 1000:6.0f}{20 * math.log10(peak):8.1f}{phone_loudness(x):8.1f}{start:10.1f}{os.path.getsize(path) / 1000:6.0f}')
        assert peak < 0.7 and abs(x[0]) < 0.001 and abs(x[-1]) < 0.001 and len(x) < (0.7 if sound == 'gather' else 1.6) * RATE, (name, sound)
    return lines


if __name__ == '__main__':
    print(f'{"":20}{"ms":>6}{"peak":>8}{"loud":>8}{"start ms":>10}{"kB":>6}')
    with multiprocessing.Pool(len(SETS)) as pool:
        for lines in pool.map(render, SETS):
            print(*lines, sep='\n')
    for path in sys.argv[1:]:
        with wave.open(path) as f:
            x = [v / 32768 for v in array.array('h', f.readframes(f.getnframes()))][::f.getnchannels()]
            print(f'{os.path.basename(path):20}{"":6}{20 * math.log10(max(map(abs, x))):8.1f}{phone_loudness(x, f.getframerate()):8.1f}')
