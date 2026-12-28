#!/usr/bin/env python3
"""Checks with the live model which words it takes from the pages of a textbook.

    python3 tool/words_check.py --self-test   the rules of the check alone, no network
    GEMINI_TEST_KEY=... python3 tool/words_check.py

Runs in GitHub Actions (.github/workflows/words-check.yml), where everybody can read the log, the
pages and the answers: the pages are made up here, never from a textbook, and the key is never
printed. Fails if the model takes a wrong word, misses a needed one or gives no usable answer.
"""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from lesson_check import plain
from text_check import many, obj, send
from voice_check import Refused

MODEL = 'gemini-helium'
LANGUAGE, HINTS = 'Indonesian', ['English']
STEP = 15  # s between the requests, four a minute
RESULTS = Path('words-check')
CLIENT = Path(__file__).parent.parent / 'lib/ai/ai_client.dart'

STYLE = '''<!doctype html><meta charset="utf-8"><style>
body { font: 40px/1.6 sans-serif; margin: 90px; } h1 { font-size: 56px; }
td { padding: 6px 60px 6px 0; } .box { border: 3px solid; padding: 16px; }
footer { position: absolute; top: 1780px; }
</style>'''

# "dengan" and "tiga" would be skipped in a text, but here the list teaches them.
LISTED = {
    'dapur': 'kitchen', 'memasak': 'to cook', 'nasi goreng': 'fried rice', 'bawang': 'onion',
    'wajan': 'frying pan', 'dengan': 'with', 'tiga': 'three', 'enak': 'tasty',
}

TEXT_OF_LIST = '''<h1>Pelajaran 5. Dapur</h1>
<p>Hari Minggu Sari bangun pagi. Ia memasak nasi goreng dengan tiga telur di dapur. Bawang sudah
ada di wajan. Adiknya duduk dekat jendela dan membaca buku. Kucing tidur di bawah meja.</p>
<p>Ayah pulang dari pasar dan membawa buah. Mereka makan bersama. Nasi goreng itu enak!</p>
<footer>26</footer>'''

LIST = ('<h1>Kosakata</h1><table>'
        + ''.join(f'<tr><td>{word}<td>{meaning}' for word, meaning in LISTED.items())
        + '</table><footer>27</footer>')

STORY = '''<h1>Pelajaran 6. Hujan</h1>
<p>Sore ini langit gelap. Budi berjalan ke stasiun. Tiba-tiba hujan turun. Ia tidak membawa payung,
dan bajunya basah.</p>
<p>Di depan toko ada seorang perempuan. Namanya Rina, umurnya 25 tahun. Ia membawa dua payung.</p>
<p>“Ambil satu payung ini,” kata Rina. “Terima kasih!” jawab Budi. Mereka pergi ke stasiun, dan
hujan itu berhenti.</p>
<footer>31</footer>'''
MAIN = {'hujan', 'payung', 'basah', 'stasiun'}
SKIPPED = {'ini', 'itu', 'ke', 'di', 'dan', 'ia', 'seorang', 'satu', 'dua'}
NAMES_AND_NUMBERS = {'budi', 'rina', '25', '31', '6'}

# The answers to the second exercise are nowhere on the page.
PRACTISED = {'kunci', 'haus', 'lapar', 'jendela', 'mahal'}
EXERCISES = '''<h1>Latihan</h1>
<p><b>1. Lengkapilah kalimat berikut dengan kata dari kotak.</b></p>
<p class="box">kunci &emsp; haus &emsp; lapar &emsp; jendela &emsp; mahal</p>
<p>a) Pintu tidak bisa dibuka. Di mana ________?<br>
b) Saya ________, saya mau minum air.<br>
c) Adik belum makan, ia ________.<br>
d) Udara panas. Tolong buka ________.<br>
e) Harga sepatu ini sangat ________.</p>
<p><b>2. Tulislah lawan kata.</b></p>
<p>a) besar – ________<br>b) panas – ________<br>c) cepat – ________</p>
<footer>48</footer>'''
TASKS = {'latihan', 'lengkapilah', 'kalimat', 'berikut', 'kata', 'kotak', 'tulislah', 'lawan', '48'}


def is_printed(term, page):
    return f' {term} ' in f" {plain(re.sub('<.*?>', ' ', page))} "


# Name, pages, words to take, is a term wrong. CHECK_CASES="1 3" asks for these two only.
CASES = [
    ('a text, then a word list', [TEXT_OF_LIST, LIST], set(LISTED),
     lambda term: term not in LISTED),
    ('a text alone', [STORY], MAIN,
     lambda term: term in SKIPPED or NAMES_AND_NUMBERS & {*term.split()}),
    ('exercises alone', [EXERCISES], PRACTISED,
     lambda term: TASKS & {*term.split()} or not is_printed(term, EXERCISES)),
]


def instruction():
    """What the app tells the model, taken from the code of the app."""
    text = re.search(r"String wordsInstruction\(.*?'''\n(.*?)''';", CLIENT.read_text(), re.S)[1]
    for name, value in {'$learning': LANGUAGE, '${hints.first}': HINTS[0],
                        "${hints.join(', ')}": ', '.join(HINTS)}.items():
        text = text.replace(name, value)
    assert '$' not in text, 'the instruction in the app has a new value'
    return text


def draw(number):
    """Makes the pages of a case into pictures of the size the app sends."""
    pictures = []
    for i, page in enumerate(CASES[number][1], 1):
        html = RESULTS / f'{number + 1}-{i}.html'
        picture = html.with_suffix('.jpg')
        html.write_text(STYLE + page)
        # A profile of its own: with a shared one the browser may never quit.
        subprocess.run(
            [os.environ.get('CHROME', 'google-chrome'), '--headless', '--no-sandbox',
             '--hide-scrollbars', f'--user-data-dir={tempfile.mkdtemp()}',
             '--window-size=1414,2000', f'--screenshot={picture.resolve()}',
             html.resolve().as_uri()],
            check=True, timeout=60, stderr=subprocess.DEVNULL)
        data = picture.read_bytes()
        # A blank page takes 17 KB, the shortest one here 55 KB.
        assert data[:2] == b'\xff\xd8' and len(data) > 30_000, f'{picture} is not a page'
        pictures.append(data)
    return pictures


def ask(key, pictures):
    """The same request as in lib/ai/ai_client.dart."""
    text = {'type': 'string'}
    return send(key, {
        'model': MODEL,
        'messages': [
            {'role': 'system', 'content': instruction()},
            {'role': 'user', 'content': [
                {'type': 'image_url', 'image_url': {
                    'url': 'data:image/jpeg;base64,' + base64.b64encode(picture).decode()}}
                for picture in pictures]}],
        'response_format': {'type': 'json_schema', 'json_schema': {
            'name': 'answer', 'strict': True, 'schema': obj(title=text, items=many(obj(
                term=text,
                translations=many(obj(lang={'type': 'string', 'enum': HINTS}, text=text)),
                note=text, doubt={'type': ['string', 'null']})))}},
    })


def compare(number, terms):
    """The words the model has missed and the ones it should not have taken."""
    _, _, needed, is_wrong = CASES[number]
    terms = [plain(term) for term in terms]
    return ([word for word in sorted(needed) if not any(f' {word} ' in f' {t} ' for t in terms)],
            [term for term in terms if is_wrong(term)])


def check(number, key, pictures):
    """Asks for one case, tells how it went and whether the words are right."""
    response = ask(key, pictures)
    (RESULTS / f'{number + 1}.json').write_text(json.dumps(response, ensure_ascii=False, indent=1))
    try:
        choice = response['choices'][0]
        terms = [item['term'] for item in json.loads(choice['message']['content'])['items']]
        missed, wrong = compare(number, terms)
    except (AttributeError, LookupError, TypeError, ValueError) as error:
        raise Refused(f'the answer cannot be read ({type(error).__name__})') from None
    print(f"  finish: {choice.get('finish_reason')}, tokens: {response.get('usage')}")
    print(f'  taken: {terms}\n  missed: {missed}\n  wrong: {wrong}', flush=True)
    return not missed and not wrong


def main():
    key = os.environ.get('GEMINI_TEST_KEY', '').strip()
    if not key:
        print('::notice::No GEMINI_TEST_KEY, the words check is skipped')
        return
    RESULTS.mkdir(exist_ok=True)
    chosen = [int(n) - 1 for n in os.environ.get('CHECK_CASES', '').split()] or range(len(CASES))
    pages = {number: draw(number) for number in chosen}  # before any request is spent
    good = 0
    for turn, (number, pictures) in enumerate(pages.items()):
        time.sleep(STEP if turn else 0)
        print(f'{number + 1}. {CASES[number][0]}', flush=True)
        try:
            good += check(number, key, pictures)
        except Refused as error:
            print(f'  refused: {error}', flush=True)
            if str(error).startswith('HTTP 429'):
                sys.exit('::error::The limit is over. This says nothing about the rule for words')
    print(f'{good} of {len(pages)} cases are right')
    if good < len(pages):
        sys.exit(1)


def self_test():
    text = instruction()
    assert text.startswith('You are given pages') and 'Never fill in the gaps' in text, text
    assert not [word for word in LISTED if not is_printed(word, LIST)]
    assert not [word for word in MAIN | SKIPPED | NAMES_AND_NUMBERS if not is_printed(word, STORY)]
    assert not [word for word in PRACTISED | TASKS if not is_printed(word, EXERCISES)]

    assert compare(0, ['Dapur', *LISTED]) == ([], [])
    assert compare(0, [*LISTED, 'telur']) == ([], ['telur'])
    assert compare(0, [word for word in LISTED if word != 'tiga']) == (['tiga'], [])
    assert compare(1, ['stasiun', 'hujan turun', 'payung', 'basah', 'toko']) == ([], [])
    assert compare(1, [*MAIN, 'dan', 'dua', 'Rina', '25 tahun'])[1] == [
        'dan', 'dua', 'rina', '25 tahun']
    assert compare(1, ['stasiun', 'payung', 'basah']) == (['hujan'], [])
    assert compare(2, [*PRACTISED, 'besar']) == ([], [])
    assert compare(2, [*PRACTISED, 'kecil', 'buka jendela', 'lawan kata'])[1] == [
        'kecil', 'buka jendela', 'lawan kata']
    assert compare(2, []) == (sorted(PRACTISED), [])
    print('The rules of the check work')


if __name__ == '__main__':
    self_test() if '--self-test' in sys.argv else main()
