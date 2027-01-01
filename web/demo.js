// Loading, slow, failed, running: in the frame of the site and on a page of its own.
const $ = (id) => document.getElementById(id);
const folder = new URL('.', location).href;
const isFramed = self !== top;
let state = '';
let slowTimer = 0;

document.documentElement.toggleAttribute('data-framed', isFramed);

const setState = (next) => {
  state = next;
  $('load').hidden = state !== 'loading';
  $('fail').hidden = state !== 'failed';
  if (isFramed) parent.postMessage(state, location.origin);
  clearTimeout(slowTimer);
};
const setSlow = (isSlow) => {
  $('slow').hidden = !isSlow;
  $('soon').hidden = isSlow;
};
const load = () => {
  setState('loading');
  setSlow(false);
  slowTimer = setTimeout(setSlow, 15000, true);
};
const fail = () => {
  if (state !== 'loading') return;
  setState('failed');
  $('fail').querySelector('h1').focus({preventScroll: true});
};

// Only our own files: an extension of the browser may have errors too.
addEventListener('error', (e) => {
  if ((e.filename || e.target.src)?.startsWith(folder)) fail();
}, true);
addEventListener('unhandledrejection', fail);
// The engine sends it. It may also come after a failure, then the app wins.
addEventListener('flutter-first-frame', () => setState('running'));

$('again').onclick = async () => {
  load();
  try {
    // Without a connection a reload would show the page of the browser instead of ours.
    await fetch(location.href, {cache: 'no-store'});
  } catch {
    return fail();
  }
  if (state !== 'running') location.reload();
};

// The app sends it on Esc.
addEventListener('message', (e) => {
  if (e.source !== self || e.data !== 'leave') return;
  if (isFramed) parent.postMessage('leave', location.origin);
  else document.querySelector('.bar a').focus();
});

if (!isFramed) {
  // The keyboard of an iPhone covers the page and moves it up, and Flutter in an element does not
  // know of it. Zooming with two fingers does the same, but keeps height * scale and moves on purpose.
  const fit = () => {
    const {height, offsetTop, scale} = visualViewport;
    document.body.style.height = `${Math.round(height * scale)}px`;
    document.body.style.translate = Math.abs(scale - 1) < 0.01 ? `0 ${offsetTop}px` : '';
  };
  visualViewport.addEventListener('resize', fit);
  visualViewport.addEventListener('scroll', fit);
}

load();
