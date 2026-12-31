// Where the first screen has two columns, the demo opens inside the drawn phone. Everywhere else the link opens the demo page itself.
const phone = document.getElementById('phone'), start = document.getElementById('start'), poster = document.getElementById('poster');
const framed = () => getComputedStyle(document.querySelector('.hero')).display === 'grid';
const label = (text, main) => { start.textContent = text; start.classList.toggle('go', main); };
let frame = null, state = '';
const open = e => {
  if (e.metaKey || e.ctrlKey || e.shiftKey || !framed()) return; // a link stays a link
  e.preventDefault();
  if (e.currentTarget.id === 'again') scrollTo(0, 0);
  if (state === 'loading' || state === 'running' && e.currentTarget.id === 'again') return frame.focus({preventScroll:true});
  state = 'loading';
  poster.querySelector('.tap span').textContent = 'Loading…';
  phone.classList.add('busy');
  if (frame) frame.remove();
  frame = Object.assign(document.createElement('iframe'), {src: demoUrl(), title: 'OpenPagelex demo'});
  frame.onload = () => { poster.hidden = true; frame.classList.add('on'); };
  phone.append(frame); frame.focus({preventScroll:true});
  label('Loading…', false);
};
start.onclick = poster.onclick = document.getElementById('again').onclick = open;
addEventListener('message', e => {
  if (e.source !== frame?.contentWindow) return;
  if (e.data === 'running') { state = 'running'; label('Start over', false); }
  if (e.data === 'failed') { state = ''; label('Try the demo', true); }
  if (e.data === 'leave') start.focus();
  if (e.data === 'install') document.getElementById('install').scrollIntoView();
  if (e.data === 'how') document.getElementById('how').scrollIntoView();
});
// on a phone "How to install" and "Pictures" of the demo page lead to a place on this page: the browser scrolls there by itself
// the row of pictures takes the keyboard only while it scrolls sideways
const row = document.querySelector('.how ol'), reach = () => row.scrollWidth > row.clientWidth + 1 ? row.tabIndex = 0 : row.removeAttribute('tabindex');
reach(); addEventListener('resize', reach);
