#!/usr/bin/env python3
"""Measures how the live voice reads whole texts: how long it takes and whether it is all there.

    python3 tool/reading_check.py --self-test   the rules alone, no network
    GEMINI_TEST_KEY=... python3 tool/reading_check.py
    python3 tool/reading_check.py --listen      what a speech model hears in the recordings, no key

Runs in GitHub Actions (.github/workflows/reading-check.yml), where everybody can read the log and
hear the recordings: the texts are written for this check, never taken from a textbook, and the
key is never printed. It only measures: fails if Google gave no recording at all.
"""
import base64
import difflib
import io
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import wave

from voice_check import API, LANGUAGE, VOICE_MODEL, Refused, explain, opener, plain, read

WAIT_BETWEEN_REQUESTS = 25  # s, the free tier is said to allow three requests a minute
TIME_LIMIT = 300  # s
RECORDINGS = 'reading-check'

STORY = '''
Hari Minggu pagi, Rani bangun sebelum matahari terbit. Dia membuka jendela kamar dan melihat langit yang masih gelap. Di dapur, ibunya sedang memasak nasi goreng dan telur. Baunya enak sekali. Setelah makan, Rani dan ibunya pergi ke pasar dengan sepeda.
Di pasar mereka membeli ikan, sayur, dan mangga. Harga mangga hari ini murah, jadi Rani membeli banyak. Tetapi di jalan pulang, hujan turun. Mereka berhenti di rumah tetangga dan minum teh panas. Rani tertawa, karena semua mangganya basah.
Tetangga mereka bernama Pak Hasan. Dia sudah tua, tetapi masih sehat dan suka bercerita. Dulu dia bekerja di kapal besar dan pergi ke banyak kota. Di dinding rumahnya ada peta lama dengan garis merah. Setiap garis adalah satu perjalanan.
"Kota mana yang paling indah?" tanya Rani. Pak Hasan melihat ke luar jendela. "Kota yang paling indah adalah kota ini," jawabnya. "Di sini ada sungai, gunung, dan orang yang saya kenal."
Hujan berhenti pada jam sepuluh. Ibu memberi Pak Hasan lima mangga dan mengucapkan terima kasih. Di jalan pulang, udara terasa dingin dan bersih. Burung kecil bernyanyi di atas pohon. Rani memikirkan peta itu. Malamnya dia mengambil kertas dan pensil, lalu menggambar peta sendiri: rumahnya, pasar, dan rumah Pak Hasan. Garis merah pertama sudah ada.
'''.strip().splitlines()

DIALOGUE = '''
Selamat pagi! Kamu mau pergi ke mana?
Selamat pagi. Saya mau pergi ke stasiun. Kereta saya berangkat jam sembilan.
Jam sembilan? Sekarang sudah jam setengah sembilan!
Ya, saya tahu. Saya bangun terlambat, dan saya lupa di mana tiket saya.
Apakah tiketnya ada di dalam tas?
Tidak ada. Saya sudah mencari di tas, di meja, dan di bawah kursi.
Coba lihat di dalam buku itu. Kamu suka menyimpan kertas di sana.
Oh, benar! Ini tiketnya. Terima kasih banyak!
Sama-sama. Mau naik mobil saya? Stasiun tidak jauh dari kantor.
Mau sekali. Kamu teman yang baik.
Ayo, cepat. Jangan lupa jaketmu, di gunung pasti dingin.
Sudah saya bawa. Saya juga membawa kopi dan roti untuk di kereta.
Berapa lama kamu di sana?
Tiga hari. Saya mau mengunjungi kakek dan nenek di desa.
Mereka pasti senang. Apa yang biasanya kalian lakukan?
Kakek suka memancing di sungai, dan nenek mengajari saya memasak ikan pedas.
Wah, enak sekali! Kapan-kapan masak untuk saya, ya.
Tentu. Minggu depan datang ke rumah saya, kita makan bersama.
Baik, saya bawa buah dan es krim. Nah, itu stasiunnya!
Masih ada sepuluh menit. Sampai jumpa hari Minggu!
Selamat jalan! Kirim foto sungainya, ya!
'''.strip().splitlines()

# Paragraphs or replies, voices (two for a dialogue, the woman first), is the sound streamed.
CASES = [
    (STORY[:2], ['Kore'], False),
    (DIALOGUE[:10], ['Kore', 'Puck'], False),
    (STORY, ['Kore'], False),
    (DIALOGUE, ['Aoede', 'Charon'], True),
]
SPEAKERS = ['woman', 'man']  # not names: a name has no reason to leave the phone


def request_body(lines, voices, is_streamed):
    style = (f'The text is in {LANGUAGE}. Read it at a calm, natural pace, '
             f'as a native speaker of {LANGUAGE} does.')
    if len(voices) == 1:
        content = [{'type': 'text', 'text': '\n\n'.join(lines),
                    'annotations': [{'type': 'speech_metadata', 'style': style}]}]
        speech = [{'voice': voices[0]}]
    else:
        content = [{'type': 'text', 'text': line, 'annotations': [
            {'type': 'speech_metadata', 'speaker': SPEAKERS[i % 2], 'style': style}]}
            for i, line in enumerate(lines)]
        speech = {'speakers': [{'speaker': speaker, 'voice': voice}
                               for speaker, voice in zip(SPEAKERS, voices)]}
    return {'model': VOICE_MODEL, 'store': False,
            'input': [{'type': 'user_input', 'content': content}],
            'response_format': {'type': 'audio'},
            'generation_config': {'speech_config': speech},
            **({'stream': True} if is_streamed else {})}


def sounds_of(interaction):
    return [part for step in interaction.get('steps', []) if step.get('type') == 'model_output'
            for part in step.get('content', []) if part.get('type') == 'audio']


def read_stream(lines, now):
    """The samples of a streamed answer, when each piece came and all the events."""
    sound, pieces, events, last = b'', [], [], {}
    for line in lines:
        if not line.startswith(b'data:') or line[5:].strip() in (b'', b'[DONE]'):
            continue
        event = json.loads(line[5:])
        events.append(event)
        delta = event.get('delta') or {}
        if delta.get('type') == 'audio':
            sound += base64.b64decode(delta['data'])
            pieces.append((now(), len(sound)))
        if event.get('event_type') in ('interaction.completed', 'error'):
            last = event
    return sound, pieces, events, last


def keep(number, answer, key):
    """Saves the answer without the sound, to see its shape without a new request."""
    text = re.sub(r'"[A-Za-z0-9+/=]{200,}"', '"..."', json.dumps(answer, indent=1))
    with open(os.path.join(RECORDINGS, f'{number + 1}.json'), 'w') as out:
        out.write(re.sub(r'\d{6,}', '#', text.replace(key, '#')))


def waiting(pieces, rate):
    """How long to wait after the first piece so that playing never has to stop."""
    if not pieces:
        return 0
    first = pieces[0][0]
    ready = [0] + [size / 2 / rate for _, size in pieces]
    return max(at - first - ready[i] for i, (at, _) in enumerate(pieces))


def check(number, key):
    lines, voices, is_streamed = CASES[number]
    text = ' '.join(lines)
    print(f'{number + 1}. {"dialogue" if len(voices) > 1 else "story"}, {len(text.split())} words, '
          f'{len(text)} characters, {len(lines)} lines, {" and ".join(voices)}'
          f'{", streamed" if is_streamed else ""}', flush=True)
    request = urllib.request.Request(
        f'{API}/interactions', json.dumps(request_body(lines, voices, is_streamed)).encode(),
        {'content-type': 'application/json', 'x-goog-api-key': key})
    start = time.monotonic()
    passed = lambda: time.monotonic() - start
    try:
        with opener.open(request, timeout=TIME_LIMIT) as answer:
            if is_streamed:
                sound, pieces, events, last = read_stream(answer, passed)
                keep(number, events, key)
                interaction = last.get('interaction') or last
            else:
                interaction = json.load(answer)
                keep(number, interaction, key)
    except urllib.error.HTTPError as error:
        raise Refused(f'HTTP {error.code}: {explain(error.read(), key)}') from None
    except (OSError, ValueError) as error:
        raise Refused(f'no answer ({type(error).__name__})') from None
    print(f'  the whole answer after {passed():.1f} s, status: {interaction.get("status")}')
    print(f'  usage: {json.dumps(interaction.get("usage"))}')
    if is_streamed:
        if not pieces:
            raise Refused('no sound')
        print(f'  {len(pieces)} pieces, the first after {pieces[0][0]:.1f} s; to play without '
              f'stops wait {waiting(pieces, 24000):.1f} s more')
        file = io.BytesIO()
        with wave.open(file, 'wb') as out:
            out.setparams((1, 2, 24000, 0, 'NONE', None))
            out.writeframes(sound)
        wav = file.getvalue()
    else:
        sounds = sounds_of(interaction)
        if not sounds:
            raise Refused('no sound')
        wav = base64.b64decode(sounds[-1]['data'])
        print(f'  sounds: {len(sounds)}, {sounds[-1].get("mime_type")}, '
              f'promised by the header: {int.from_bytes(wav[4:8], "little") + 8} of {len(wav)} bytes')
    with open(os.path.join(RECORDINGS, f'{number + 1}.wav'), 'wb') as out:
        out.write(wav)
    samples, rate = read(wav)
    seconds = len(samples) / rate
    letters = sum(c.isalpha() for c in text)
    print(f'  {seconds:.1f} s of sound, {letters / seconds:.1f} letters a second, '
          f'{len(wav) / 1e6:.1f} MB', flush=True)


def main():
    key = os.environ.get('GEMINI_TEST_KEY', '').strip()
    if not key:
        print('::notice::No GEMINI_TEST_KEY, the reading check is skipped')
        return
    os.makedirs(RECORDINGS, exist_ok=True)
    good = 0
    for number in range(len(CASES)):
        if number:
            time.sleep(WAIT_BETWEEN_REQUESTS)
        try:
            check(number, key)
            good += 1
        except Refused as error:
            print(f'  refused: {error}', flush=True)
            if re.match('HTTP 4(01|03|29)', str(error)):
                break  # the key or the limit: the next one would fail too
        except (AttributeError, LookupError, TypeError, ValueError) as error:
            print(f'  the answer cannot be read: {type(error).__name__}', flush=True)
    print(f'{good} of {len(CASES)} texts are read')
    if not good:
        sys.exit(1)


def differences(expected, heard):
    a, b = plain(expected.split()), plain(heard.split())
    matcher = difflib.SequenceMatcher(None, a, b, autojunk=False)
    return [f'{" ".join(a[i:j]) or "-"} > {" ".join(b[k:m]) or "-"}'
            for kind, i, j, k, m in matcher.get_opcodes() if kind != 'equal']


def listen():
    import numpy
    from faster_whisper import WhisperModel
    model = WhisperModel('medium', device='cpu', compute_type='int8')
    for number, (lines, _, _) in enumerate(CASES, 1):
        path = os.path.join(RECORDINGS, f'{number}.wav')
        if not os.path.exists(path):
            continue
        with open(path, 'rb') as file:
            samples, rate = read(file.read())
        # At 16 kHz, as the model wants it. Its own reader of files breaks with the newest PyAV.
        sound = numpy.interp(numpy.arange(0, len(samples), rate / 16000),
                             numpy.arange(len(samples)), samples).astype('float32') / 32768
        pieces = list(model.transcribe(sound, language='id')[0])
        print(f'{number}. heard, with the start in seconds:')
        for piece in pieces:
            print(f'  {piece.start:.1f} {piece.text.strip()}')
        heard = ' '.join(piece.text for piece in pieces)
        print(f'  written > heard: {differences(" ".join(lines), heard)}', flush=True)


def self_test():
    dialogue = request_body(DIALOGUE[:2], ['Kore', 'Puck'], True)
    turns = dialogue['input'][0]['content']
    assert [t['annotations'][0]['speaker'] for t in turns] == SPEAKERS
    assert turns[0]['text'] == DIALOGUE[0] and dialogue['stream']
    assert 'stream' not in request_body(STORY, ['Kore'], False)
    data = base64.b64encode(b'\0' * 48000).decode()  # one second
    events = [{'event_type': 'step.delta', 'delta': {'type': 'audio', 'data': data}}] * 2 + [
        {'event_type': 'interaction.completed', 'interaction': {'status': 'completed'}}]
    times = iter([2, 5])
    sound, pieces, answers, last = read_stream(
        [b'event: x\n', *(b'data: ' + json.dumps(e).encode() + b'\n' for e in events)],
        lambda: next(times))
    assert len(sound) == 96000 and len(answers) == 3
    assert last['interaction']['status'] == 'completed'
    assert waiting(pieces, 24000) == 2, 'the second piece comes 3 s later, 1 s is played'
    assert differences('Apa kabar? Baik.', 'apa malam baik') == ['kabar > malam']
    for lines, _, _ in CASES:
        print(f'{len(" ".join(lines).split())} words')
    print('The rules work')


if __name__ == '__main__':
    self_test() if '--self-test' in sys.argv else listen() if '--listen' in sys.argv else main()
