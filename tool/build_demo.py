#!/usr/bin/env python3
"""Builds the demo for browsers into build/demo.

    python3 tool/build_demo.py

Downloads SQLite for browsers from the author of the package `sqlite3`: the version of pubspec.lock,
checked by its SHA-256.
"""
import hashlib
import json
import pathlib
import re
import shutil
import subprocess
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'build' / 'demo'

# After an update of the package: take the file of its release, check it and put its sum here.
SQLITE_SHA256 = {
    '3.9.4': 'fec1762150ee9d59a31c164b3b045fdf03f21e11420cb23c6ab174170e7918ca',
}


def sqlite_version(lock):
    return re.search(r'^  sqlite3:\n(?:    .*\n)*?    version: "(.+)"', lock, re.M).group(1)


def expected_sum(version):
    if version not in SQLITE_SHA256:
        raise SystemExit(f'sqlite3 {version}: no SHA-256 of sqlite3.wasm for this version. '
                         'Add it to SQLITE_SHA256 in tool/build_demo.py.')
    return SQLITE_SHA256[version]


def check_sqlite(version, data):
    found = hashlib.sha256(data).hexdigest()
    if found != expected_sum(version):
        raise SystemExit(f'sqlite3 {version}: sqlite3.wasm has a wrong SHA-256, it was not used.\n'
                         f'expected {expected_sum(version)}\nfound    {found}')


def download_sqlite():
    version = sqlite_version((ROOT / 'pubspec.lock').read_text())
    expected_sum(version)
    url = ('https://github.com/simolus3/sqlite3.dart/releases/download/'
           f'sqlite3-{version}/sqlite3.wasm')
    with urllib.request.urlopen(url, timeout=60) as answer:
        data = answer.read()
    check_sqlite(version, data)
    return data


def add_bold(flutter):
    """Flutter brings only the regular Roboto, and a browser would draw bold texts with it."""
    fonts = flutter / 'bin/cache/artifacts/material_fonts'
    folder = 'fonts/fallback'
    for name in ['Roboto-Bold.ttf', 'Roboto_LICENSE.txt']:
        shutil.copy(fonts / name, OUT / 'assets' / folder)
    manifest = OUT / 'assets/FontManifest.json'
    families = json.loads(manifest.read_text())
    roboto = next(it for it in families if it['family'] == 'Roboto')
    roboto['fonts'].append({'asset': f'{folder}/Roboto-Bold.ttf'})
    manifest.write_text(json.dumps(families))


def main():
    sqlite = download_sqlite()
    flutter = shutil.which('flutter')
    if not flutter:
        raise SystemExit('flutter is not in PATH')
    version = subprocess.run([flutter, '--version', '--machine'], check=True, capture_output=True)
    subprocess.run(
        [flutter, 'build', 'web', '--release', '--target', 'lib/demo/main.dart',
         '--no-web-resources-cdn', '--no-wasm-dry-run', '--output', str(OUT)],
        cwd=ROOT, check=True)
    (OUT / 'sqlite3.wasm').write_bytes(sqlite)
    shutil.copytree(ROOT / 'site/demo', OUT, dirs_exist_ok=True)
    add_bold(pathlib.Path(json.loads(version.stdout)['flutterRoot']))
    print(f'Built {OUT}')


if __name__ == '__main__':
    main()
