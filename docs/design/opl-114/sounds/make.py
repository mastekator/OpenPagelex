#!/usr/bin/env python3
"""Every sound of OpenPagelex is computed here from sine waves and noise. No samples, no recordings, no third-party material.

python3 make.py            writes <set>/<sound>.wav next to this file and prints what was measured
python3 make.py voice.wav  also measures a recording of the voice, to compare loudness

Needs only the standard library. The noise has a fixed seed, so the files are the same on every run.
"""
import array, math, multiprocessing, os, random, sys, wave

RATE = 44100
TAU = 2 * math.pi
HERE = os.path.dirname(os.path.abspath(__file__))

# Loudness of each sound, dB, by the loudest 200 ms after the filters in phone_loudness().
# The system voice reads a word at -15 to -18 on the same scale (see README), so every sound stays below it.
LEVEL = {'correct-1': -23, 'correct-2': -23, 'correct-3': -23, 'typo': -25, 'mistake': -25, 'skip': -29, 'drops': -24, 'finish': -20}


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


# --- Set 1, "drops": water. A falling drop is heard twice: a tiny click when it touches the water, then, a moment later,
# the air bubble it dragged under. The bubble rings with one pure tone that climbs and is gone in a tenth of
# a second. Pitches are not from a scale: with a scale it turns into a melody and stops being water.
# Recordings of real drops (measured, not used) ring at 1200 to 1600 Hz, in a hollow space.


def bubble(f, rise=0.8, fade=0.024, attack=0.002):
    out, phase = [], 0.0
    for n in range(int(fade * 9 * RATE)):
        t = n / RATE
        phase += TAU * f * (1 + rise * min(1.1, t / (fade * 2.6)) ** 1.4) / RATE
        out.append(math.sin(phase) * min(1, t / attack) * math.exp(-max(0, t - attack) / fade))
    return out


def drop(f, rise=0.8, fade=0.024, click=1.3, gap=0.014, seed=1):
    out = noise(0.02, 0.0025, 1800, 7000, seed)
    out = [v * click for v in out]
    add(out, gap, bubble(f, rise, fade))
    return out


def glug(f, rise, fade, attack=0.012):
    """A big bubble deep under water: low, round, without a click. Its skin trembles, so the tone does too."""
    return [v * (1 - 0.35 * math.sin(TAU * 21 * n / RATE) ** 2) for n, v in enumerate(bubble(f, rise, fade, attack))]


def drops_set():
    water = lambda x, wet=0.5, ring=0.32: room(x, wet, ring, 0.55)

    def correct(f, seed):  # "plip!": one clear drop and the droplet it throws up
        out = drop(f, 0.7, 0.026, seed=seed)
        add(out, 0.088, drop(f * 1.62, 0.6, 0.013, 0.7, 0.008, seed + 1), 0.34)
        return water(out)

    typo = drop(820, 0.55, 0.026, 0.6, seed=5)
    add(typo, 0.26, drop(1750, 0.5, 0.011, 0.8, 0.006, 6), 0.32)  # the drop that jumped out

    mistake = glug(430, 0.34, 0.062)  # "glub": a big bubble deep down, then a smaller one comes up
    add(mistake, 0.40, glug(560, 0.45, 0.036, 0.008), 0.42)

    drops = silence(0.01)
    for i, f in enumerate((930, 1240, 1060, 1480)):
        add(drops, i * 0.13, drop(f, 0.7, 0.022, seed=10 + i), 0.8 + 0.07 * i)

    finish = [v * 0.30 for v in noise(0.5, 0.11, 900, 5200, 20)]  # a splash, a rain of droplets climbing up, three clear drops at the end
    rnd = random.Random(8)
    for i in range(17):
        k = i / 16
        add(finish, 0.02 + 0.52 * k ** 1.15 + rnd.uniform(0, 0.018), drop((620 + 1150 * k) * rnd.uniform(0.82, 1.22), 0.7, rnd.uniform(0.013, 0.026), 0.9, 0.010, 30 + i), rnd.uniform(0.45, 0.85))
    for at, f, g in ((0.60, 1050, 0.9), (0.73, 1390, 1.0), (0.89, 1850, 0.6)):
        add(finish, at, drop(f, 0.7, 0.030, seed=int(f)), g)
    return {'correct-1': correct(1080, 1), 'correct-2': correct(1230, 2), 'correct-3': correct(960, 3), 'typo': water(typo), 'mistake': water(mistake, 0.4, 0.28),
            'skip': water(glug(640, 0.22, 0.026, 0.006), 0.3, 0.2), 'drops': water(drops), 'finish': water(finish, 0.6, 0.5)}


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
    return {'correct-1': correct((-5, 0, 4), 1), 'correct-2': correct((-3, 2, 5), 4), 'correct-3': correct((0, -5, 4), 7), 'typo': wood(typo), 'mistake': wood(mistake, 0.25, 0.3),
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


def render(name):
    lines = []
    for sound, x in {'drops': drops_set, 'notes': notes_set}[name]().items():
        x, path = finish_file(x, LEVEL[sound]), os.path.join(HERE, name, sound + '.wav')
        peak = max(map(abs, x))
        start = next(n for n, v in enumerate(x) if abs(v) > peak * 0.3) / RATE * 1000
        save(path, x)
        lines.append(f'{name + "/" + sound:20}{len(x) / RATE * 1000:6.0f}{20 * math.log10(peak):8.1f}{phone_loudness(x):8.1f}{start:10.1f}{os.path.getsize(path) / 1000:6.0f}')
        assert peak < 0.7 and abs(x[0]) < 0.001 and abs(x[-1]) < 0.001 and len(x) < 1.6 * RATE, (name, sound)
    return lines


if __name__ == '__main__':
    print(f'{"":20}{"ms":>6}{"peak":>8}{"loud":>8}{"start ms":>10}{"kB":>6}')
    with multiprocessing.Pool(2) as pool:
        for lines in pool.map(render, ('drops', 'notes')):
            print(*lines, sep='\n')
    for path in sys.argv[1:]:
        with wave.open(path) as f:
            x = [v / 32768 for v in array.array('h', f.readframes(f.getnframes()))][::f.getnchannels()]
            print(f'{os.path.basename(path):20}{"":6}{20 * math.log10(max(map(abs, x))):8.1f}{phone_loudness(x, f.getframerate()):8.1f}')
