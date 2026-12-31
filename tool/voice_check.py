#!/usr/bin/env python3
"""Checks with the live voice that one recording of several words can be cut into words.

    python3 tool/voice_check.py --self-test   the cutting rules alone, no network
    GEMINI_TEST_KEY=... python3 tool/voice_check.py

Runs in GitHub Actions (.github/workflows/voice-check.yml), where everybody can read the log and
the recordings: the words are common ones, never from a textbook, and the key is never printed.
Fails if the voice gives no recording, a recording does not cut cleanly, another model hears other
words or Google rejects the request to listen. If the other model does not answer, is overloaded or
over its limit, or gives no list, the words are "not checked": a warning, not a failure.
"""
import array
import base64
import contextlib
import http.client
import io
import json
import math
import os
import re
import sys
import tempfile
import time
import urllib.error
import urllib.request
import wave
from unittest import mock

API = 'https://generativelanguage.googleapis.com/v1beta'
VOICE_MODEL = 'gemini-3.8-flash-lite-tts'
LISTEN_MODEL = 'gemini-3.8-flash'
LANGUAGE = 'Indonesian'
VOICE_TIMEOUT = 120  # s
LISTEN_TIMEOUT = 240  # s, both batches at their slowest still fit in the 15 minutes of the job
WAIT_BETWEEN_REQUESTS = 25  # s, the free tier is said to allow three requests a minute
RECORDINGS = 'voice-check'

# Short words, phrases and stops inside a word are the hard cases.
BATCHES = [
    ['air', 'ya', 'di', 'buku', 'terima kasih', 'rumah', 'selamat pagi', 'ini', 'itu', 'makan',
     'kakak', 'es', 'sekolah', 'sama-sama', 'tidak'],
    ['api', 'ke', 'teh', 'pasar', 'orang tua', 'hujan', 'nasi goreng', 'empat', 'dua', 'pintu',
     'besar', 'kecil', 'selamat malam', 'apa kabar', 'sampai jumpa'],
]

# shortcut: a copy of the rules in lib/speech/cut_recording.dart, change both together.
FRAME = 0.01      # s, the step of measuring loudness
QUIET = 0.01      # of the loudest frame: anything below is silence (-40 dB)
MIN_PAUSE = 0.35  # s of silence between two words
MIN_MARGIN = 1.5  # the shortest pause between words to the longest one inside a word


class Refused(Exception):
    """No usable answer. The text is safe to print."""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None  # or the key would go to another address


opener = urllib.request.build_opener(NoRedirect)


def explain(body, key):
    """What Google says about a refusal, without the key and the number of the project."""
    try:
        error = json.loads(body)['error']
        limits = [f"{v.get('quotaId')} = {v.get('quotaValue')}"
                  for detail in error.get('details', []) for v in detail.get('violations', [])]
        text = ' '.join([str(error.get('message')), *limits])
    except (ValueError, LookupError, TypeError, AttributeError):
        text = 'the answer is not the usual error'
    return re.sub(r'\d{6,}', '#', text.replace(key, '#'))[:1000]


def post(path, key, body, timeout):
    request = urllib.request.Request(
        f'{API}/{path}', json.dumps(body).encode(),
        {'content-type': 'application/json', 'x-goog-api-key': key})
    try:
        with opener.open(request, timeout=timeout) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as error:
        raise Refused(f'HTTP {error.code}: {explain(error.read(), key)}') from None
    except (OSError, http.client.HTTPException, ValueError) as error:
        raise Refused(f'no answer ({type(error).__name__})') from None


def voice(key, words):
    """The recording of all [words], as the bytes of a WAV file."""
    answer = post('interactions', key, {
        'model': VOICE_MODEL,
        'store': False,
        'input': [{'type': 'user_input', 'content': [{
            'type': 'text',
            'text': ' <long pause> '.join(f'{word}.' for word in words),
            'annotations': [{
                'type': 'speech_metadata',
                'style': f'The text is in {LANGUAGE}. It is a list of separate words and phrases. '
                         'Pronounce each one clearly and on its own, '
                         f'as a native speaker of {LANGUAGE} does.'}],
        }]}],
        'response_format': {'type': 'audio'},
        'generation_config': {'speech_config': [{'voice': 'Kore'}]},
    }, VOICE_TIMEOUT)
    if answer.get('status') != 'completed':
        raise Refused(f"the answer is not finished: {answer.get('status')}")
    sounds = [part['data'] for step in answer.get('steps', []) if step.get('type') == 'model_output'
              for part in step.get('content', []) if part.get('type') == 'audio']
    if len(sounds) != 1:
        raise Refused(f'{len(sounds)} recordings in the answer')
    return base64.b64decode(sounds[0])


def heard(key, wav):
    """What another model hears. It is not told which words to expect."""
    started = time.monotonic()
    try:
        answer = post(f'models/{LISTEN_MODEL}:generateContent', key, {
            'contents': [{'parts': [
                {'inline_data': {'mime_type': 'audio/wav', 'data': base64.b64encode(wav).decode()}},
                {'text': f'The recording is a list of separate {LANGUAGE} words and short phrases '
                         'with a pause after each. Write down every item exactly as you hear it, '
                         'in order. Keep repeated items. Do not add, skip or correct anything.'}]}],
            'generationConfig': {
                'responseMimeType': 'application/json',
                'responseSchema': {'type': 'ARRAY', 'items': {'type': 'STRING'}},
                # The default, MEDIUM, is the likely reason for no answer in 120 s.
                'thinkingConfig': {'thinkingLevel': 'LOW'}},
        }, LISTEN_TIMEOUT)
    finally:
        print(f'  listening took {time.monotonic() - started:.0f} s')
    try:
        print(f"  thinking tokens: {answer.get('usageMetadata', {}).get('thoughtsTokenCount')}")
        parts = answer['candidates'][0]['content']['parts']
        items = json.loads(''.join(p.get('text', '') for p in parts if not p.get('thought')))
    except (AttributeError, LookupError, TypeError, ValueError):
        items = None
    if not isinstance(items, list):
        raise Refused('the listening model gave no list')
    return [str(item) for item in items]


def read(wav):
    try:
        with wave.open(io.BytesIO(wav)) as file:
            if file.getsampwidth() != 2 or file.getnchannels() != 1:
                raise Refused('the recording is not 16-bit mono')
            # The length in the header may be wrong: this reads what there is.
            return array.array('h', file.readframes(file.getnframes())), file.getframerate()
    except (wave.Error, EOFError, ValueError):
        raise Refused('the recording is not a WAV file') from None


def cut(samples, rate, words):
    """The pieces in seconds, the pauses between and inside them, and the reasons for doubt."""
    size = int(rate * FRAME)
    loud = [math.sqrt(sum(s * s for s in samples[i:i + size]) / size)
            for i in range(0, len(samples) - size + 1, size)]
    limit = max(loud, default=0) * QUIET
    sound = [i for i, value in enumerate(loud) if value > limit]
    if not sound:
        return [], [], [], ['silence only']
    pieces, between, inside = [[sound[0], sound[0] + 1]], [], []
    for i in sound[1:]:
        pause = round((i - pieces[-1][1]) * FRAME, 2)
        if pause >= MIN_PAUSE:
            between.append(pause)
            pieces.append([i, i])
        elif pause > 0:
            inside.append(pause)
        pieces[-1][1] = i + 1
    pieces = [(a * FRAME, b * FRAME) for a, b in pieces]

    doubts = []
    if len(pieces) != len(words):
        doubts.append(f'{len(pieces)} pieces for {len(words)} words')
    if between and inside and min(between) < max(inside) * MIN_MARGIN:
        doubts.append(f'a pause of {min(between):.2f} s between words, '
                      f'{max(inside):.2f} s inside a word')
    if len(pieces) == len(words):
        for word, (a, b) in zip(words, pieces):
            letters = sum(c.isalpha() for c in word)
            low, high = 0.08 + 0.025 * letters, 0.9 + 0.16 * letters
            if not low <= b - a <= high:
                doubts.append(f'"{word}" takes {b - a:.2f} s, not {low:.2f} to {high:.2f}')
    return pieces, between, inside, doubts


def plain(words):
    return [re.sub(r'[\W_]+', '', word.lower()) for word in words]


def record(number, key, words):
    """Asks for one recording and prints how it cuts. Its WAV file, and True if it cuts cleanly."""
    wav = voice(key, words)
    with open(os.path.join(RECORDINGS, f'{number}.wav'), 'wb') as file:
        file.write(wav)
    samples, rate = read(wav)
    pieces, between, inside, doubts = cut(samples, rate, words)
    print(f'  {len(samples) / rate:.1f} s, {len(pieces)} pieces for {len(words)} words')
    print(f'  pauses between words: {between}')
    print(f'  pauses inside words, from 0.05 s: {[p for p in inside if p >= 0.05]}')
    print('  pieces: ' + ', '.join(f'{b - a:.2f}' for a, b in pieces))
    for doubt in doubts:
        print(f'  doubt: {doubt}')
    print('  cutting: ' + ('failed' if doubts else 'ok'))
    return wav, not doubts


def run(key):
    """Checks all batches. False if the voice, the cutting or our request to listen is at fault."""
    clean, same, other, rejected, limited = 0, 0, 0, False, False
    for number, words in enumerate(BATCHES, 1):
        if number > 1:
            time.sleep(WAIT_BETWEEN_REQUESTS)
        print(f'Batch {number}: {", ".join(words)}', flush=True)
        try:
            wav, cuts = record(number, key, words)
        except Refused as error:
            print(f'  refused: {error}')
            if re.match('HTTP 4', str(error)):
                break  # the limit, the key or the request: the next one would fail too
            continue
        clean += cuts
        if limited:
            print('  by ear: not checked, the limit is spent')
            continue
        try:
            items = heard(key, wav)
        except Refused as error:
            # Only a limit, an overload or no answer is Google's side. The rest is ours to fix.
            rejected = bool(re.match('HTTP (?!429|5)', str(error)))
            limited = str(error).startswith('HTTP 429')
            print('  by ear: ' + ('THE REQUEST IS REJECTED' if rejected else 'not checked')
                  + f': {error}')
            if rejected:
                break
            continue
        if plain(items) == plain(words):
            same += 1
            print('  by ear: the same words')
        else:
            other += 1
            print('  by ear: OTHER WORDS: ' + ' | '.join(items))
    total = len(BATCHES)
    good = clean == total and not other and not rejected
    if good and same < total:
        print('::warning::The cutting is right, but not all words are checked by ear')
    print(f'{clean} of {total} batches are cut right. By ear: {same} with the same words, '
          f'{other} with other words, {total - same - other} NOT CHECKED'
          + (', the request to listen is rejected' if rejected else ''))
    return good


def main():
    key = os.environ.get('GEMINI_TEST_KEY', '').strip()
    if not key:
        print('::notice::No GEMINI_TEST_KEY, the voice check is skipped')
        return
    os.makedirs(RECORDINGS, exist_ok=True)
    if not run(key):
        sys.exit(1)


def self_test():
    rate = 24000

    def sounds(*parts):  # silence and sound by turns, in seconds
        out = array.array('h')
        for i, seconds in enumerate(parts):
            out.extend(int(8000 * math.sin(n * 0.05)) if i % 2 else 0
                       for n in range(int(seconds * rate)))
        return out

    def doubts(*parts):
        return cut(sounds(*parts), rate, ['air', 'terima kasih', 'ya'])[3]

    good = (.3, .4, .8, .4, .1, .4, .8, .3, .3)
    pieces = cut(sounds(*good), rate, ['air', 'terima kasih', 'ya'])[0]
    assert not doubts(*good), doubts(*good)
    assert abs(pieces[1][0] - 1.5) < .03 and abs(pieces[1][1] - 2.4) < .03, pieces
    assert doubts(.3, .4, .8, .9, .3), 'a word is missing'
    assert doubts(.3, .4, .8, .9, .8, .3, .8, .3, .3), 'a word too many'
    assert doubts(.3, .4, .4, .4, .3, .4, .4, .3, .3), 'a pause inside a word is as long'
    assert doubts(.3, .4, .8, .9, .8, 3, .3), 'a word is too long'
    assert doubts(1), 'silence'
    refusal = json.dumps({'error': {'message': 'Key SECRET of project 123456789', 'details': [
        {'violations': [{'quotaId': 'PerDay', 'quotaValue': '10'}]}]}})
    assert explain(refusal, 'SECRET') == 'Key # of project # PerDay = 10'

    # The whole check of two batches with answers of our own instead of the network.
    words = ['air', 'terima kasih', 'ya']

    def wav(*parts):
        out = io.BytesIO()
        with wave.open(out, 'wb') as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(rate)
            file.writeframes(sounds(*parts).tobytes())
        return base64.b64encode(out.getvalue()).decode()

    def checked(*ears, recording=good):
        """Whether the check passes, its log and the number of requests to listen."""
        ears, listened = list(ears), []

        def answer(request, timeout):
            if request.full_url.endswith('/interactions'):
                return io.BytesIO(json.dumps({'status': 'completed', 'steps': [
                    {'type': 'model_output', 'content': [
                        {'type': 'audio', 'data': wav(*recording)}]}]}).encode())
            listened.append(json.loads(request.data)['generationConfig']['thinkingConfig'])
            ear = ears.pop(0)
            if isinstance(ear, Exception):
                raise ear
            if isinstance(ear, int):
                raise urllib.error.HTTPError(request.full_url, ear, '', None,
                                             io.BytesIO(refusal.encode()))
            return io.BytesIO(json.dumps({'candidates': [
                {'content': {'parts': [{'text': json.dumps(ear)}]}}]}).encode())

        log = io.StringIO()
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(log), \
                mock.patch.dict(globals(), BATCHES=[words, words], RECORDINGS=folder,
                                WAIT_BETWEEN_REQUESTS=0), \
                mock.patch.object(opener, 'open', answer):
            passed = run('SECRET')
        assert 'SECRET' not in log.getvalue(), 'the key is printed'
        assert all(thinking == {'thinkingLevel': 'LOW'} for thinking in listened), listened
        return passed, log.getvalue(), len(listened)

    passed, log, listened = checked(words, words)
    assert passed and listened == 2 and '::warning::' not in log, log
    for silent in TimeoutError(), http.client.IncompleteRead(b''), 503, {'a': 'list'}, None:
        passed, log, listened = checked(silent, words)
        assert passed and listened == 2 and '::warning::' in log, log
        assert '2 of 2 batches are cut right' in log and '1 NOT CHECKED' in log, log
    passed, log, listened = checked(429)
    assert passed and listened == 1 and '::warning::' in log and '2 NOT CHECKED' in log, log
    passed, log, listened = checked(400)
    assert not passed and listened == 1 and 'the request to listen is rejected' in log, log
    passed, log, _ = checked(words, ['air', 'terima', 'ya'])
    assert not passed and '1 with other words' in log, log
    passed, log, _ = checked(TimeoutError(), TimeoutError(), recording=(.3, .4, .8, .9, .3))
    assert not passed and '0 of 2 batches are cut right' in log, log
    print('The cutting rules and the verdicts work')


if __name__ == '__main__':
    self_test() if '--self-test' in sys.argv else main()
