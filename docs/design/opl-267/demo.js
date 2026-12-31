// Loading, slow, failed, running. In the mockup the load is played: see "When you press" in the panel. On the real site "ready" comes from the app.
const $ = id => document.getElementById(id), SLOW = 15000, mode = Viewer.get('load') || '';
const only = id => { $('load').hidden = id !== 'load'; $('fail').hidden = id !== 'fail'; };
const late = on => { $('slow').hidden = !on; $('soon').hidden = on; }, tell = s => self === top || parent.postMessage(s, '*');
let app = null, slowT = 0;
const run = () => {
  app?.remove(); only('load'); late(mode === 'slow'); clearTimeout(slowT);
  if (mode === 'slow' || mode === 'wait') return; // stays here for a look
  if (mode === 'fail') return void setTimeout(() => { only('fail'); tell('failed'); $('fail').querySelector('h1').focus({preventScroll:true}); }, Viewer.get('still') ? 0 : 1600);
  slowT = setTimeout(() => late(true), SLOW);
  setTimeout(() => {
    app = Object.assign(document.createElement('iframe'), {src: `app/?screen=${Viewer.get('screen') || 'today'}&lang=en${Viewer.get('still') ? '&still=1' : ''}${Viewer.theme() ? '&theme=' + Viewer.theme() : ''}`, title: 'OpenPagelex demo'});
    $('stage').append(app);
  }, Viewer.get('still') ? 0 : 1600);
};
const to = where => self === top || document.documentElement.dataset.framed == null ? location = `index.html#${where}` : parent.postMessage(where, '*');
addEventListener('message', e => {
  if (e.source !== app?.contentWindow) return;
  if (e.data === 'ready') { clearTimeout(slowT); $('load').hidden = true; app.classList.add('on'); tell('running'); if (Viewer.get('msg')) app.contentWindow.postMessage('show-in-app', '*'); else if (!Viewer.get('still')) app.focus(); }
  if (e.data === 'install') to('install');
  if (e.data === 'leave') self === top ? document.querySelector('.bar a').focus() : parent.postMessage('leave', '*');
});
document.addEventListener('click', e => { const a = e.target.closest('[data-to]'); if (a) { e.preventDefault(); to(a.dataset.to); } });
$('again').onclick = run;
if ('js' in document.documentElement.dataset) run();
