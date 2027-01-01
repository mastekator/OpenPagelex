#!/usr/bin/env python3
"""Builds the site with the demo into build/site.

    python3 tool/build_site.py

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
SITE = ROOT / 'build' / 'site'
DEMO = SITE / 'demo'

# After an update of the package: take the file of its release, check it and put its sum here.
SQLITE_SHA256 = {
    '3.9.4': 'fec1762150ee9d59a31c164b3b045fdf03f21e11420cb23c6ab174170e7918ca',
}


def sqlite_version(lock):
    return re.search(r'^  sqlite3:\n(?:    .*\n)*?    version: "(.+)"', lock, re.M).group(1)


def expected_sum(version):
    if version not in SQLITE_SHA256:
        raise SystemExit(f'sqlite3 {version}: no SHA-256 of sqlite3.wasm for this version. '
                         'Add it to SQLITE_SHA256 in tool/build_site.py.')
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
        shutil.copy(fonts / name, DEMO / 'assets' / folder)
    manifest = DEMO / 'assets/FontManifest.json'
    families = json.loads(manifest.read_text())
    roboto = next(it for it in families if it['family'] == 'Roboto')
    roboto['fonts'].append({'asset': f'{folder}/Roboto-Bold.ttf'})
    manifest.write_text(json.dumps(families))


def with_version(page, pubspec):
    """The version without the number of the build."""
    version = re.search(r'^version: ([^+\s]+)', pubspec, re.M).group(1)
    if '{{version}}' not in page:
        raise SystemExit('site/index.html has no place for the version')
    return page.replace('{{version}}', version)


def add_pages():
    shutil.copytree(ROOT / 'site', SITE, dirs_exist_ok=True)
    page = SITE / 'index.html'
    page.write_text(with_version(page.read_text(), (ROOT / 'pubspec.yaml').read_text()))
    for picture in [*ROOT.glob('assets/brand/step-*.png'), ROOT / 'assets/brand/link.png']:
        shutil.copy(picture, SITE)
    shutil.copy(ROOT / 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png', SITE / 'icon.png')
    shutil.copy(ROOT / 'assets/fonts/ShantellSans-OFL.txt', SITE / 'fonts')


def main():
    sqlite = download_sqlite()
    flutter = shutil.which('flutter')
    if not flutter:
        raise SystemExit('flutter is not in PATH')
    version = subprocess.run([flutter, '--version', '--machine'], check=True, capture_output=True)
    subprocess.run(
        [flutter, 'build', 'web', '--release', '--target', 'lib/demo/main.dart',
         # Builds JavaScript too, for browsers that cannot run it.
         '--wasm', '--no-web-resources-cdn', '--output', str(DEMO)],
        cwd=ROOT, check=True)
    (DEMO / 'sqlite3.wasm').write_bytes(sqlite)
    add_bold(pathlib.Path(json.loads(version.stdout)['flutterRoot']))
    add_pages()
    print(f'Built {SITE}')


if __name__ == '__main__':
    main()
