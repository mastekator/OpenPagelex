#!/usr/bin/env python3
"""Opens build/demo in Chrome. Fails if the app does not start or asks another address for anything.

    python3 tool/check_demo.py           after tool/build_demo.py
    python3 tool/check_demo.py --serve   only serves the demo, to look at it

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

DEMO = pathlib.Path(__file__).resolve().parent.parent / 'build' / 'demo'
CHROMES = ['google-chrome', 'google-chrome-stable',
           '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome']
START_SECONDS = 60
# For what the app loads after its first screen.
QUIET_SECONDS = 3

# The page has a policy of its own. This one stays even if somebody deletes that.
POLICY = "default-src 'self' data: blob: 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval'"

# A blocked request never reaches a server, only the page knows of it.
WATCH = '''
const tell = (kind, text) =>
  fetch('/report', {method: 'POST', body: JSON.stringify([kind, String(text)])});
document.addEventListener('securitypolicyviolation', (e) =>
  tell('another address or forbidden code', `${e.blockedURI} (${e.effectiveDirective})`));
addEventListener('error', (e) => tell('error', e.error || e.message || e.target.src), true);
addEventListener('unhandledrejection', (e) => tell('error', e.reason));
for (const level of ['log', 'error']) {
  const print = console[level];
  console[level] = (...args) => { print(...args); tell('error', args.join(' ')); };
}
const labels = () => [...document.querySelectorAll('flt-semantics-host *')]
  .map((e) => e.getAttribute('aria-label') || (e.children.length ? '' : e.textContent)).join('\\n');
const timer = setInterval(() => {
  if (!labels().includes(READY)) return;
  clearInterval(timer);
  tell('ready', '');
}, 200);
'''
# The button of Today that starts the review of the lesson.
READY = 'Review'


class Server(http.server.SimpleHTTPRequestHandler):
    reports = queue.Queue()

    def end_headers(self):
        self.send_header('Content-Security-Policy', POLICY)
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()

    def do_GET(self):
        path = self.path.split('?')[0]
        if path == '/watch.js':
            self._send(f'const READY = {json.dumps(READY)};{WATCH}', 'text/javascript')
        elif path == '/check':
            page = (DEMO / 'index.html').read_text()
            self._send(page.replace('<head>', '<head><script src="watch.js"></script>', 1),
                       'text/html')
        else:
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


def main():
    if not (DEMO / 'index.html').exists():
        raise SystemExit('No build/demo: run tool/build_demo.py first')
    is_check = '--serve' not in sys.argv
    server = http.server.ThreadingHTTPServer(
        ('127.0.0.1', 0 if is_check else 8000),
        functools.partial(Server, directory=str(DEMO)))
    address = f'http://127.0.0.1:{server.server_port}/'
    if not is_check:
        print(address)
        return server.serve_forever()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    chrome = os.environ.get('CHROME') or next(filter(None, map(shutil.which, CHROMES)), None)
    if not chrome:
        raise SystemExit('Chrome is not found: set CHROME')
    started = time.monotonic()
    # A profile of its own: with the usual one a Chrome that is already open would take the page.
    browser = subprocess.Popen(
        [chrome, '--headless=new', f'--user-data-dir={DEMO.parent / "demo-chrome"}',
         '--no-first-run', '--window-size=390,844', f'{address}check'],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        problems, is_ready = watch(Server.reports)
    finally:
        browser.terminate()
        browser.wait(timeout=20)
    if not is_ready:
        problems.append('the app has not started')
    if problems:
        raise SystemExit('\n'.join(problems))
    print(f'The demo works, checked in {time.monotonic() - started:.0f} s')


if __name__ == '__main__':
    main()
