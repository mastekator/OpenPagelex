// Where the first screen has two columns, the demo opens inside the drawn phone. Everywhere else the links open the page of the demo.
const phone = document.getElementById('phone');
const start = document.getElementById('start');
const poster = document.getElementById('poster');
const again = document.getElementById('again');
let frame = null;
let state = '';

const setState = (next) => {
  state = next;
  start.textContent = {loading: 'Loading…', running: 'Start over'}[state] ?? 'Try the demo';
  start.classList.toggle('go', state === 'failed');
};

const open = (e) => {
  const isFramed = getComputedStyle(document.querySelector('.hero')).display === 'grid';
  if (e.metaKey || e.ctrlKey || e.shiftKey || !isFramed) return; // A link stays a link.
  e.preventDefault();
  if (e.currentTarget === again) scrollTo(0, 0);
  if (state === 'loading' || (state === 'running' && e.currentTarget === again)) {
    return frame.focus({preventScroll: true});
  }
  setState('loading');
  poster.querySelector('.tap span').textContent = 'Loading…';
  poster.hidden = false;
  phone.classList.add('busy');
  frame?.remove();
  frame = Object.assign(document.createElement('iframe'), {src: 'demo/', title: 'OpenPagelex demo'});
  phone.append(frame);
  frame.focus({preventScroll: true});
  // The page of the demo tells of its own failures, but not that it has not come itself.
  const asked = frame;
  fetch('demo/').then((answer) => answer.ok || Promise.reject(answer.status)).catch(() => {
    if (frame !== asked || frame.classList.contains('on')) return;
    frame.remove();
    phone.classList.remove('busy');
    poster.querySelector('.tap span').textContent = 'The demo didn’t start';
    setState('failed');
    start.focus({preventScroll: true});
  });
};
start.onclick = poster.onclick = again.onclick = open;

addEventListener('message', (e) => {
  if (!frame || e.source !== frame.contentWindow) return;
  if (e.data === 'leave') return start.focus();
  if (e.data === 'loading') {
    poster.hidden = true;
    frame.classList.add('on');
  }
  setState(e.data);
});

// The row of pictures takes the keyboard only while it scrolls sideways.
const row = document.querySelector('.how ol');
const reach = () => {
  if (row.scrollWidth > row.clientWidth + 1) row.tabIndex = 0;
  else row.removeAttribute('tabindex');
};
reach();
addEventListener('resize', reach);
