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


def bend(points, t):
    """A value that goes smoothly through (time, value) points."""
    if t <= points[0][0]:
        return points[0][1]
    for (a, x), (b, y) in zip(points, points[1:]):
        if t < b:
            k = (t - a) / (b - a)
            return x + (y - x) * k * k * (3 - 2 * k)
    return points[-1][1]


def note(semitones, base=587.33):
    return base * 2 ** (semitones / 12)


# --- Set 1, "drops": water. A bubble under water is a sine that slides up while it fades


def bubble(f, slide=0.5, fade=0.05, length=0.26, attack=0.003, splash=0.05, seed=1):
    rnd, out, phase, low = random.Random(seed), [], 0.0, 0.0
    for n in range(int(length * RATE)):
        t = n / RATE
        phase += TAU * f * (1 + slide * (1 - math.exp(-t / 0.045))) / RATE
        low += (rnd.uniform(-1, 1) - low) * 0.25  # a soft tick where the drop meets the surface
        env = min(1, t / attack) * math.exp(-max(0, t - attack) / fade)
        out.append((math.sin(phase) + 0.12 * math.sin(2 * phase)) * env + low * splash * math.exp(-t / 0.006) * min(1, t / 0.001))
    return out


def drops_set():
    def correct(step):  # a small drop and a bigger answer from the surface
        out = silence(0.01)
        add(out, 0, bubble(note(-3 + step), 0.35, 0.035), 0.7)
        add(out, 0.075, bubble(note(2 + step), 0.6, 0.06, 0.34))
        return out

    typo = silence(0.01)
    add(typo, 0, bubble(note(-3), 0.3, 0.05))
    add(typo, 0.26, bubble(note(7), 0.35, 0.03, seed=2), 0.3)  # the drop that jumped out

    mistake = silence(0.01)  # a big slow bubble that sinks, then a small one comes back
    add(mistake, 0, bubble(note(-7), -0.28, 0.09, 0.42, 0.012, 0.02))
    add(mistake, 0.40, bubble(note(-10), 0.3, 0.05, attack=0.008, splash=0.02), 0.45)

    drops = silence(0.01)
    for i, s in enumerate((-5, -3, 0, 4)):
        add(drops, i * 0.13, bubble(note(s), 0.4, 0.045, seed=i), 0.8 + 0.07 * i)

    finish = silence(0.01)  # a splash: many drops upwards, the last ones ring
    for i, (at, s) in enumerate(((0, -5), (0.05, 0), (0.10, 4), (0.16, 2), (0.21, 7), (0.29, 9), (0.40, 12), (0.52, 7), (0.60, 16))):
        add(finish, at, bubble(note(s), 0.35, 0.05 + 0.012 * i, 0.55, seed=i), (0.9, 0.9, 0.9, 0.6, 0.9, 0.6, 1, 0.35, 0.3)[i])
    return {'correct-1': correct(0), 'correct-2': correct(2), 'correct-3': correct(-1), 'typo': typo, 'mistake': mistake,
            'skip': bubble(note(-8), 0.12, 0.05, attack=0.01, splash=0.01), 'drops': drops, 'finish': finish}


# --- Set 2, "notes": wooden bars under water. Tones of one chord, rolled, with a wet slide at the start


def bar(f, fade=0.16, length=0.7, scoop=-0.06, attack=0.004, soft=1.0):
    out, phase = [], 0.0
    for n in range(int(length * RATE)):
        t = n / RATE
        phase += TAU * f * (1 + scoop * math.exp(-t / 0.018)) / RATE
        out.append(min(1, t / attack) * (math.sin(phase) * math.exp(-t / fade)
                   + 0.22 * soft * math.sin(2 * phase) * math.exp(-t / (fade * 0.45))
                   + 0.10 * soft * math.sin(3.93 * phase) * math.exp(-t / 0.03)))
    return out


def notes_set():
    def correct(order):  # the chord D F# A in a quick roll, not a two-note chime
        out = silence(0.01)
        for i, s in enumerate(order):
            add(out, i * 0.045, bar(note(s), 0.09 + 0.03 * i, 0.5), 0.7 + 0.15 * i)
        return out

    typo = silence(0.01)
    add(typo, 0, bar(note(-5), 0.13, 0.5))
    add(typo, 0.26, bar(note(7), 0.05, 0.25, 0.08), 0.28)

    mistake = silence(0.01)  # one damped low bar that bends down a little, then the same one, quieter and straight
    add(mistake, 0, bar(note(-8), 0.13, 0.5, 0.07, 0.012, 0.6))
    add(mistake, 0.40, bar(note(-5), 0.10, 0.4, -0.05, 0.010, 0.4), 0.4)

    drops = silence(0.01)
    for i, s in enumerate((-8, -5, -3, 2)):
        add(drops, i * 0.13, bar(note(s), 0.10, 0.45), 0.8 + 0.07 * i)

    finish = silence(0.01)  # the roll goes up twice and opens into the whole chord
    for at, s, g, fade in ((0, -5, .7, .1), (.05, 0, .75, .1), (.10, 4, .8, .12), (.22, 2, .7, .1), (.27, 7, .8, .12), (.32, 9, .8, .14), (.46, 0, .7, .2), (.475, 7, .7, .2), (.49, 12, .9, .22), (.505, 16, .4, .18)):
        add(finish, at, bar(note(s), fade, 1.1), g)
    return {'correct-1': correct((-5, 0, 4)), 'correct-2': correct((-3, 2, 5)), 'correct-3': correct((0, -5, 4)), 'typo': typo, 'mistake': mistake,
            'skip': bar(note(-8), 0.06, 0.3, 0, 0.010, 0.3), 'drops': drops, 'finish': finish}


# --- Set 3, "voices": the blots themselves. A tiny throat: harmonics shaped by two resonances, like vowels

VOWEL = {'m': (300, 900, 0.10), 'u': (420, 950, 0.55), 'o': (600, 1050, 0.8), 'a': (950, 1500, 1.0), 'i': (430, 2500, 0.75)}


def blot(pitch, vowels, length, wobble=0.0, breath=0.0, attack=0.015, release=0.07, seed=1):
    """pitch: (time, Hz) points. vowels: (time, letter) points."""
    rnd, out, phase, low = random.Random(seed), [], 0.0, 0.0
    f1, f2, open_ = ([(t, VOWEL[v][i]) for t, v in vowels] for i in range(3))
    gains = []
    for n in range(int(length * RATE)):
        t = n / RATE
        f = bend(pitch, t) * (1 + wobble * math.sin(TAU * 7.5 * t) * min(1, t / 0.12))
        phase += TAU * f / RATE
        if n % 64 == 0:  # the mouth moves slowly, no need to follow it every sample
            a, b, o = bend(f1, t), bend(f2, t), bend(open_, t)
            target = [(1 / h) * (1 / (1 + ((h * f - a) / 160) ** 2) + 0.55 * o / (1 + ((h * f - b) / 220) ** 2) + 0.05) for h in range(1, 13) if h * f < 6500]
            gains = target if not gains else [x + (y - x) * 0.35 for x, y in zip(gains + [0.0] * (len(target) - len(gains)), target)]
        low += (rnd.uniform(-1, 1) - low) * 0.3
        env = min(1, t / attack) * min(1, max(0, (length - t) / release))
        out.append(env * env * (3 - 2 * env) * (sum(g * math.sin((h + 1) * phase) for h, g in enumerate(gains)) + low * breath))
    return out


def voices_set():
    def correct(k):  # "oo-ee!"
        return blot([(0, 400 * k), (0.07, 430 * k), (0.17, 660 * k), (0.27, 620 * k)], [(0, 'u'), (0.08, 'u'), (0.17, 'i')], 0.29, 0.012)

    typo = blot([(0, 420), (0.10, 470), (0.2, 455)], [(0, 'm'), (0.07, 'o'), (0.2, 'm')], 0.22)  # "mm-o", content, mouth nearly shut
    add(typo, 0.26, blot([(0, 760), (0.07, 940)], [(0, 'u'), (0.07, 'i')], 0.09, release=0.05), 0.3)

    mistake = blot([(0, 430), (0.12, 400), (0.3, 320)], [(0, 'o'), (0.12, 'o'), (0.3, 'u')], 0.34, 0.01, attack=0.03, release=0.14)  # "o-oo", a sigh
    add(mistake, 0.40, blot([(0, 350), (0.14, 420)], [(0, 'm'), (0.14, 'm')], 0.18, attack=0.03), 0.6)  # "mm", never mind

    drops = silence(0.01)
    for i, f in enumerate((440, 494, 587, 740)):  # "poo poo poo pee"
        add(drops, i * 0.13, blot([(0, f * 0.82), (0.04, f), (0.1, f * 1.04)], [(0, 'm'), (0.03, 'u'), (0.1, 'i' if i == 3 else 'u')], 0.115, attack=0.006, release=0.06), 0.85 + 0.05 * i)

    finish = silence(0.01)  # all three cheer: blue, pink, yellow
    for at, k, g, s in ((0, 1, 1, 1), (0.09, 1.26, 0.75, 2), (0.17, 1.5, 0.65, 3)):
        add(finish, at, blot([(0, 420 * k), (0.12, 470 * k), (0.26, 700 * k), (0.42, 587 * k), (0.8, 587 * k)], [(0, 'u'), (0.12, 'u'), (0.26, 'i'), (0.42, 'a'), (0.7, 'a')], 0.78 - at * 0.5, 0.018, release=0.3, seed=s), g)
    return {'correct-1': correct(1), 'correct-2': correct(1.12), 'correct-3': correct(0.94), 'typo': typo, 'mistake': mistake,
            'skip': blot([(0, 390), (0.12, 370)], [(0, 'm'), (0.12, 'm')], 0.17, attack=0.03), 'drops': drops, 'finish': finish}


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
    for sound, x in {'drops': drops_set, 'notes': notes_set, 'voices': voices_set}[name]().items():
        x, path = finish_file(x, LEVEL[sound]), os.path.join(HERE, name, sound + '.wav')
        peak = max(map(abs, x))
        start = next(n for n, v in enumerate(x) if abs(v) > peak * 0.3) / RATE * 1000
        save(path, x)
        lines.append(f'{name + "/" + sound:20}{len(x) / RATE * 1000:6.0f}{20 * math.log10(peak):8.1f}{phone_loudness(x):8.1f}{start:10.1f}{os.path.getsize(path) / 1000:6.0f}')
        assert peak < 0.7 and abs(x[0]) < 0.001 and abs(x[-1]) < 0.001 and len(x) < 1.6 * RATE, (name, sound)
    return lines


if __name__ == '__main__':
    print(f'{"":20}{"ms":>6}{"peak":>8}{"loud":>8}{"start ms":>10}{"kB":>6}')
    with multiprocessing.Pool(3) as pool:
        for lines in pool.map(render, ('drops', 'notes', 'voices')):
            print(*lines, sep='\n')
    for path in sys.argv[1:]:
        with wave.open(path) as f:
            x = [v / 32768 for v in array.array('h', f.readframes(f.getnframes()))][::f.getnchannels()]
            print(f'{os.path.basename(path):20}{"":6}{20 * math.log10(max(map(abs, x))):8.1f}{phone_loudness(x, f.getframerate()):8.1f}')
