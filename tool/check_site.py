#!/usr/bin/env python3
"""Opens build/site in Chrome, as in the folder of GitHub Pages: the page, the demo on its own (also
as in an old browser and as in Safari) and a demo that fails and is tried again. Fails if something
does not work or asks another address.

    python3 tool/check_site.py           after tool/build_site.py
    python3 tool/check_site.py --serve   only serves the site, to look at it

Set CHROME if Chrome is not where it usually is.
"""
import functools
import http.server
import json
import os
import pathlib
import queue
import shutil
import subprocess
import sys
import threading
import time

SITE = pathlib.Path(__file__).resolve().parent.parent / 'build' / 'site'
FOLDER = '/OpenPagelex/'
CHROMES = ['google-chrome', 'google-chrome-stable',
           '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome']
START_SECONDS = 60
# For what the app loads after its first screen.
QUIET_SECONDS = 3

# The pages have policies of their own. This one stays even if somebody deletes them.
POLICY = "default-src 'self' data: blob: 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval'"

# Runs in both pages, before anything else of them. In a block: the pages have names of their own.
WATCH = '''{
const tell = (kind, text) =>
  fetch('/report', {method: 'POST', body: JSON.stringify([kind, String(text)])});
// A blocked request never reaches a server, only the page knows of it.
document.addEventListener('securitypolicyviolation', (e) =>
  tell('another address or forbidden code', `${e.blockedURI} (${e.effectiveDirective})`));
addEventListener('error', (e) => tell('error', e.error || e.message || e.target.src), true);
addEventListener('unhandledrejection', (e) => tell('error', e.reason));
for (const level of ['log', 'error']) {
  const print = console[level];
  console[level] = (...args) => { print(...args); tell('error', args.join(' ')); };
}

// Flutter chooses its build by these two.
if (CHECK === 'old') WebAssembly.validate = () => false;
if (CHECK === 'safari') {
  Object.defineProperty(navigator, 'vendor', {value: 'Apple Computer, Inc.'});
}

const until = async (test) => {
  while (!test()) await new Promise((done) => setTimeout(done, 200));
};
const appIsIn = (page) => [...page.querySelectorAll('flt-semantics-host *')]
  .some((e) => (e.getAttribute('aria-label') || e.textContent).includes(READY));
const start = () => document.getElementById('start');
const demo = () => document.querySelector('iframe').contentDocument;

const CHECKS = {
  page: async () => {
    for (const image of document.images) {
      image.loading = 'eager';
      await image.decode();
    }
    for (const link of document.querySelectorAll('a[href^="#"]')) {
      if (!document.querySelector(link.hash)) tell('no place on the page', link.hash);
    }
    if (performance.getEntriesByType('resource').some((e) => e.name.includes('/demo/'))) {
      tell('error', 'the demo is loaded before it is asked for');
    }
    start().click();
    await until(() => start().textContent === 'Start over' && appIsIn(demo()));
  },
  demo: async () => {
    await until(() => appIsIn(document));
    const build = CHECK === 'old' ? 'main.dart.js' : 'main.dart.wasm';
    if (!performance.getEntriesByType('resource').some((e) => e.name.endsWith(build))) {
      tell('error', `${build} is not used`);
    }
    // A large font of the browser: the hidden label of a small button is larger than the button.
    document.documentElement.style.fontSize = '310%';
    const buttons = () => [...document.querySelectorAll('flt-semantics[role=button]')];
    const named = (name) => buttons().find((e) => e.textContent === name);
    named('Lessons').click();
    await until(() => named('New lesson'));
    for (const button of buttons()) {
      const {left, right, top, bottom} = button.getBoundingClientRect();
      const isOutside = (x, y) => x < left - 1 || x > right + 1 || y < top - 1 || y > bottom + 1;
      for (let x = 5; x < innerWidth; x += 10) {
        for (let y = 5; y < innerHeight; y += 10) {
          if (isOutside(x, y) && document.elementsFromPoint(x, y).includes(button)) {
            tell('error', `a tap at ${x},${y} is caught by a button elsewhere: ${button.textContent}`);
            x = y = Infinity;
          }
        }
      }
    }
  },
  failure: async () => {
    const ask = window.fetch;
    window.fetch = () => Promise.reject();
    start().click();
    await until(() => start().textContent === 'Try the demo');
    window.fetch = ask;
    const missing = document.getElementById('missing');
    if (!missing.textContent) tell('error', 'the page does not tell that the demo has not come');
    start().click();
    if (missing.textContent) tell('error', 'the page still tells of the failure before');
    await until(() => start().textContent === 'Try the demo');
    if (demo().getElementById('fail').hidden) tell('error', 'a failure is not shown');
    demo().getElementById('again').click();
    await until(() => start().textContent === 'Start over' && appIsIn(demo()));
  },
};
CHECKS.old = CHECKS.safari = CHECKS.demo;
if (self === top) {
  addEventListener('load', () =>
    CHECKS[CHECK]().then(() => tell('ready', ''), (e) => tell('error', e)));
}
}'''
# The button of Today that starts the review of the lesson.
READY = 'Review'


class Server(http.server.SimpleHTTPRequestHandler):
    reports = queue.Queue()
    # What is opened now, a key of CHECKS. None if the site is only served.
    check = None
    # A file that is missing once.
    broken = None

    def end_headers(self):
        self.send_header('Content-Security-Policy', POLICY)
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()

    def do_GET(self):
        path = self.path.split('?')[0]
        if path == '/watch.js':
            values = f'const READY = {json.dumps(READY)}, CHECK = {json.dumps(self.check)};'
            self._send(values + WATCH, 'text/javascript')
        elif not path.startswith(FOLDER):
            self.send_error(404)
        elif path == Server.broken:
            Server.broken = None
            super().send_error(404)
        elif self.check and path.endswith('/'):
            page = (SITE / path.removeprefix(FOLDER) / 'index.html').read_text()
            self._send(page.replace('<head>', '<head><script src="/watch.js"></script>', 1),
                       'text/html')
        else:
            self.path = self.path.removeprefix(FOLDER[:-1])
            super().do_GET()

    def do_POST(self):
        body = self.rfile.read(int(self.headers['Content-Length']))
        self.reports.put(tuple(json.loads(body)))
        self._send('', 'text/plain')

    def send_error(self, code, *args, **kwargs):
        self.reports.put(('missing file', f'{code} {self.path}'))
        super().send_error(code, *args, **kwargs)

    def log_message(self, *args):
        pass

    def _send(self, text, kind):
        body = text.encode()
        self.send_response(200)
        self.send_header('Content-Type', f'{kind}; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def watch(reports):
    """Returns the problems and whether the app has started."""
    problems, is_ready, end = [], False, time.monotonic() + START_SECONDS
    while (left := end - time.monotonic()) > 0:
        try:
            kind, text = reports.get(timeout=left)
        except queue.Empty:
            break
        if kind != 'ready':
            problems.append(f'{kind}: {text}')
            # It will hardly start now, but there may be more to tell.
            end = min(end, time.monotonic() + QUIET_SECONDS)
        elif not is_ready:
            is_ready, end = True, time.monotonic() + QUIET_SECONDS
    return problems, is_ready


def check(name, chrome, address):
    """Opens the address in Chrome and returns the problems."""
    Server.check, Server.reports = name, queue.Queue()
    size = '390,844' if address.endswith('demo/') else '1280,800'
    # A profile of its own: with the usual one a Chrome that is already open would take the page.
    browser = subprocess.Popen(
        [chrome, '--headless=new', f'--user-data-dir={SITE.parent / "site-chrome"}',
         # Without WebGL Flutter takes JavaScript, and a computer of CI has no graphics card.
         '--no-first-run', '--enable-unsafe-swiftshader', f'--window-size={size}', address],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        problems, is_ready = watch(Server.reports)
    finally:
        browser.terminate()
        browser.wait(timeout=20)
    if not is_ready:
        problems.append('it has not come to its end')
    return problems


def main():
    if not (SITE / 'index.html').exists():
        raise SystemExit('No build/site: run tool/build_site.py first')
    is_check = '--serve' not in sys.argv
    server = http.server.ThreadingHTTPServer(
        ('127.0.0.1', 0 if is_check else 8000),
        functools.partial(Server, directory=str(SITE)))
    address = f'http://127.0.0.1:{server.server_port}{FOLDER}'
    if not is_check:
        print(address)
        return server.serve_forever()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    chrome = os.environ.get('CHROME') or next(filter(None, map(shutil.which, CHROMES)), None)
    if not chrome:
        raise SystemExit('Chrome is not found: set CHROME')
    started = time.monotonic()
    problems = [f'page: {it}' for it in check('page', chrome, address)]
    for name in ['demo', 'old', 'safari']:
        problems += [f'{name}: {it}' for it in check(name, chrome, f'{address}demo/')]
    Server.broken = f'{FOLDER}demo/main.dart.wasm'
    problems += [f'failure: {it}' for it in check('failure', chrome, address)
                 if 'main.dart.wasm' not in it and 'HTTP status code' not in it]
    if problems:
        raise SystemExit('\n'.join(problems))
    print(f'The site works, checked in {time.monotonic() - started:.0f} s')


if __name__ == '__main__':
    main()
