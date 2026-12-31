#!/usr/bin/env python3
"""Measures how the live voice reads dialogues: how long it takes, whether it is all there and
whether the app finds where each reply begins.

    python3 tool/reading_check.py --self-test   the rules alone, no network
    GEMINI_TEST_KEY=... python3 tool/reading_check.py
    flutter test tool/reply_starts.dart         where the app finds the replies, no key
    python3 tool/reading_check.py --listen      where a speech model hears them, no key

Runs in GitHub Actions (.github/workflows/reading-check.yml), where everybody can read the log and
hear the recordings: the texts are written for this check, never taken from a textbook, and the
key is never printed. It only measures: fails if Google gave no recording at all.
"""
import base64
import difflib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

from voice_check import API, VOICE_MODEL, Refused, explain, opener, read

WAIT_BETWEEN_REQUESTS = 25  # s, the free tier is said to allow three requests a minute
TIME_LIMIT = 300  # s
RECORDINGS = 'reading-check'

INDONESIAN = '''
Permisi, apakah kamar ini masih kosong?
Masih. Silakan masuk, Bu.
Wah, terang sekali! Jendelanya menghadap ke mana?
Ke kebun. Pagi hari banyak burung di sana.
Ada dapur?
Ada, di lantai bawah. Dipakai bersama tiga orang.
Berapa harganya sebulan?
Satu juta, sudah termasuk air dan listrik.
Hmm, agak mahal. Boleh saya membawa sepeda?
Boleh. Simpan saja di garasi, tetapi pintunya dikunci jam 22:00.
Saya sering pulang malam.
Tidak apa-apa. Nanti saya beri kunci sendiri.
Kalau begitu, saya ambil!
Bagus. Kapan Ibu mau pindah?
'''

SPANISH = '''
Hola, vengo a recoger mi bicicleta.
Buenas tardes. ¿De qué color es?
Verde, con una cesta delante.
Ah, sí. Le cambié la rueda, pero el freno todavía hace ruido.
¿Es grave?
No, para nada. Necesito media hora más.
Vale, espero aquí. ¿Tiene agua?
Claro, en la mesa. Cuidado con el perro, le gusta jugar con los zapatos.
¡Qué gracioso! ¿Cuántos años tiene?
Cinco. Se llama Trueno, aunque tiene miedo de las tormentas.
Pobrecito.
Mire, ya está lista. Son 18,50.
Perfecto. ¡Muchas gracias, y hasta pronto!
'''

GERMAN = '''
Entschuldigung, ist dieser Platz noch frei?
Ja, natürlich. Setzen Sie sich!
Danke. Fährt der Zug direkt nach Hamburg?
Nein, Sie müssen in Hannover umsteigen. Das dauert aber nur zehn Minuten.
Oh, das ist knapp.
Keine Sorge. Der andere Zug wartet meistens.
Reisen Sie oft auf dieser Strecke?
Jede Woche. Meine Tochter wohnt dort, und ich passe auf die Kinder auf.
Wie schön! Wie alt sind sie?
Drei und sechs. Der Kleine redet den ganzen Tag, die Große liest lieber.
Möchten Sie einen Apfel?
Gern, vielen Dank. Wann kommen wir an?
Um 16:45, wenn alles klappt.
'''

JAPANESE = '''
いらっしゃいませ。何名様ですか。
二人です。窓の近くは空いていますか。
はい、こちらへどうぞ。
ありがとうございます。おすすめは何ですか。
今日は魚のスープです。朝、港で買いました。
おいしそう！それを二つお願いします。
お飲み物は？
私は水で、友達は温かいコーヒーをください。
かしこまりました。
あの、すみません。ケーキもありますか。
ございます。りんごと、いちごと、チーズの3種類です。
うーん、迷いますね。いちごにします。
では、食事の後にお持ちします。
'''

LONG_INDONESIAN = '''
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
'''

# With the code of the language for the speech model. One is written without spaces.
CASES = [(language, code, text.split('\n')[1:-1]) for language, code, text in [
    ('Indonesian', 'id', INDONESIAN),
    ('Spanish', 'es', SPANISH),
    ('German', 'de', GERMAN),
    ('Japanese', 'ja', JAPANESE),
    ('Indonesian', 'id', LONG_INDONESIAN),
]]
# As in lib/speech/voice_request.dart. Not names: a name has no reason to leave the phone.
VOICES = {'woman': 'Aoede', 'man': 'Charon'}


def request_body(lines, language):
    style = (f'The text is in {language}. Read it at a calm, natural pace, '
             f'as a native speaker of {language} does.')
    speakers = list(VOICES)
    return {'model': VOICE_MODEL, 'store': False,
            'input': [{'type': 'user_input', 'content': [
                {'type': 'text', 'text': line, 'annotations': [
                    {'type': 'speech_metadata', 'speaker': speakers[i % 2], 'style': style}]}
                for i, line in enumerate(lines)]}],
            'response_format': {'type': 'audio'},
            'generation_config': {'speech_config': {'speakers': [
                {'speaker': speaker, 'voice': voice} for speaker, voice in VOICES.items()]}}}


def sounds_of(interaction):
    return [part for step in interaction.get('steps', []) if step.get('type') == 'model_output'
            for part in step.get('content', []) if part.get('type') == 'audio']


def keep(number, answer, key):
    """Saves the answer without the sound, to see its shape without a new request."""
    text = re.sub(r'"[A-Za-z0-9+/=]{200,}"', '"..."', json.dumps(answer, indent=1))
    with open(os.path.join(RECORDINGS, f'{number + 1}.json'), 'w') as out:
        out.write(re.sub(r'\d{6,}', '#', text.replace(key, '#')))


def check(number, key):
    language, _, lines = CASES[number]
    text = ' '.join(lines)
    print(f'{number + 1}. {language}, {len(text)} characters, {len(lines)} replies', flush=True)
    request = urllib.request.Request(
        f'{API}/interactions', json.dumps(request_body(lines, language)).encode(),
        {'content-type': 'application/json', 'x-goog-api-key': key})
    start = time.monotonic()
    try:
        with opener.open(request, timeout=TIME_LIMIT) as answer:
            interaction = json.load(answer)
            keep(number, interaction, key)
    except urllib.error.HTTPError as error:
        raise Refused(f'HTTP {error.code}: {explain(error.read(), key)}') from None
    except (OSError, ValueError) as error:
        raise Refused(f'no answer ({type(error).__name__})') from None
    print(f'  the whole answer after {time.monotonic() - start:.1f} s, '
          f'status: {interaction.get("status")}')
    print(f'  usage: {json.dumps(interaction.get("usage"))}')
    sounds = sounds_of(interaction)
    if not sounds:
        raise Refused('no sound')
    wav = base64.b64decode(sounds[-1]['data'])
    print(f'  sounds: {len(sounds)}, {sounds[-1].get("mime_type")}, '
          f'promised by the header: {int.from_bytes(wav[4:8], "little") + 8} of {len(wav)} bytes')
    with open(os.path.join(RECORDINGS, f'{number + 1}.wav'), 'wb') as out:
        out.write(wav)
    # For tool/reply_starts.dart.
    with open(os.path.join(RECORDINGS, f'{number + 1}.txt'), 'w', encoding='utf-8') as out:
        out.write('\n'.join(lines))
    samples, rate = read(wav)
    seconds = len(samples) / rate
    letters = sum(c.isalpha() for c in text)
    print(f'  {seconds:.1f} s of sound, {letters / seconds:.1f} letters a second, '
          f'{len(wav) / 1e6:.1f} MB', flush=True)


def main():
    os.makedirs(RECORDINGS, exist_ok=True)
    key = os.environ.get('GEMINI_TEST_KEY', '').strip()
    if not key:
        print('::notice::No GEMINI_TEST_KEY, the reading check is skipped')
        return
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


def tokens(text):
    """The words, or the characters of a script that has no spaces between words."""
    return re.findall(r'[\u3040-\u30ff\u3400-\u9fff]|[^\W_]+', text.lower())


def matcher(a, b):
    return difflib.SequenceMatcher(None, a, b, autojunk=False)


def differences(expected, heard):
    a, b = tokens(expected), tokens(heard)
    return [f'{" ".join(a[i:j]) or "-"} > {" ".join(b[k:m]) or "-"}'
            for kind, i, j, k, m in matcher(a, b).get_opcodes() if kind != 'equal']


def heard_starts(lines, words):
    """When each reply begins by [words], pairs of a start and a text. None if its beginning was
    heard as something else."""
    written, first = [], []
    for line in lines:
        first.append(len(written))
        written += tokens(line)
    heard = [(token, start if i == 0 else None)
             for start, word in words for i, token in enumerate(tokens(word))]
    same = {i + n: j + n for i, j, size in
            matcher(written, [token for token, _ in heard]).get_matching_blocks()
            for n in range(size)}
    return [heard[same[i]][1] if i in same else None for i in first]


def compare(found, heard):
    """The lines to print about what the app has [found], and what the speech model has [heard]."""
    verdict = 'sure' if found['isSure'] else 'NOT SURE, no reply would be shown'
    if 'starts' not in found:
        return [f'{verdict}: nothing matches']
    show = lambda start: '?' if start is None else f'{start:.1f}'
    known = [(abs(a - b), i) for i, (a, b) in enumerate(zip(found['starts'], heard), 1)
             if b is not None]
    far, reply = max(known, default=(0, 0))
    return [
        f'{verdict}: margin {float(found["margin"]):.1f} (1.5 or more is good), '
        f'better without a reply by {float(found["skipped"]):.1f} (less than 8 is good)',
        f'{sum(d <= 0.5 for d, _ in known)} of {len(heard)} starts are within 0.5 s, '
        f'{len(heard) - len(known)} not checked, the greatest difference is {far:.2f} s '
        f'(reply {reply}); found in {found["milliseconds"]} ms',
        'app/heard: ' + ' '.join(f'{show(a)}/{show(b)}' for a, b in zip(found['starts'], heard))]


def listen():
    import numpy
    from faster_whisper import WhisperModel
    model = WhisperModel('medium', device='cpu', compute_type='int8')
    unsure = total = 0
    for number, (language, code, lines) in enumerate(CASES, 1):
        path = os.path.join(RECORDINGS, str(number))
        if not os.path.exists(path + '.starts.json'):
            continue
        with open(path + '.wav', 'rb') as file:
            samples, rate = read(file.read())
        with open(path + '.starts.json') as file:
            found = json.load(file)
        # At 16 kHz, as the model wants it. Its own reader of files breaks with the newest PyAV.
        sound = numpy.interp(numpy.arange(0, len(samples), rate / 16000),
                             numpy.arange(len(samples)), samples).astype('float32') / 32768
        pieces = list(model.transcribe(sound, language=code, word_timestamps=True)[0])
        words = [(word.start, word.word) for piece in pieces for word in piece.words]
        print(f'{number}. {language}')
        for line in compare(found, heard_starts(lines, words)):
            print(f'  {line}')
        heard = ' '.join(piece.text for piece in pieces)
        print(f'  written > heard: {differences(" ".join(lines), heard)}', flush=True)
        unsure += not found['isSure']
        total += 1
    print(f'Not sure in {unsure} of {total} recordings')


def self_test():
    body = request_body(['Apa kabar?', 'Baik.'], 'Indonesian')
    turns = body['input'][0]['content']
    assert [t['annotations'][0]['speaker'] for t in turns] == ['woman', 'man']
    assert turns[0]['text'] == 'Apa kabar?'
    assert differences('Apa kabar? Baik.', 'apa malam baik') == ['kabar > malam']
    words = [(0.1, ' Apa'), (0.5, ' kabar?'), (1.9, ' Baik,'), (2.4, ' Dewi.')]
    assert heard_starts(['Apa kabar?', 'Baik, Dewi.'], words) == [0.1, 1.9]
    assert heard_starts(['Apa kabar?', 'Naik, Dewi.'], words) == [0.1, None]
    words = [(0, 'そう'), (0.4, 'です。'), (2, 'はい')]
    assert heard_starts(['そうです。', 'はい。'], words) == [0, 2]
    found = {'isSure': True, 'starts': [0, 2.8, 4], 'margin': '3.0', 'skipped': '-Infinity',
             'milliseconds': 5}
    report = compare(found, [0.1, 1.9, None])
    assert report[0].startswith('sure: margin 3.0')
    assert '1 of 3 starts are within 0.5 s, 1 not checked' in report[1]
    assert '0.90 s (reply 2)' in report[1]
    assert compare({'isSure': False}, [0]) == ['NOT SURE, no reply would be shown: nothing matches']
    for language, _, lines in CASES:
        print(f'{language}: {len(lines)} replies, {len(" ".join(lines))} characters')
    print('The rules work')


if __name__ == '__main__':
    self_test() if '--self-test' in sys.argv else listen() if '--listen' in sys.argv else main()
