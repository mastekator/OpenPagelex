// The panel of the mockup, not a part of the site. The choice lives in this tab; frames get theirs in the address (bare=1).
const Viewer = (() => {
  const url = new URLSearchParams(location.search), bare = url.has('bare'), root = document.documentElement;
  const get = k => url.get(k) ?? (bare ? null : sessionStorage.getItem('v291' + k)) ?? '';
  const isDark = () => (get('theme') || (matchMedia('(prefers-color-scheme:dark)').matches ? 'dark' : 'light')) === 'dark';
  // The site follows the system: a chosen theme rewrites its conditions, so its files stay as they are.
  const paint = () => {
    const t = get('theme'); root.style.fontSize = get('big') ? '212.5%' : ''; if (!t) return;
    const media = t === 'dark' ? 'all' : 'not all'; root.style.colorScheme = t;
    for (const s of document.styleSheets) for (const r of s.cssRules) if (r.media?.mediaText.includes('prefers-color-scheme')) r.media.mediaText = media;
    document.querySelectorAll('source[media]').forEach(s => s.media = media);
  };
  const GROUPS = [['Show','page',[['index.html','The site'],['pictures.html','Pictures'],['all.html','All screens']]], ['Theme','theme',[['','System'],['light','Light'],['dark','Dark']]], ['Text','big',[['','Normal'],['1','200%']]]];
  addEventListener('DOMContentLoaded', () => {
    paint(); if (bare) return;
    const here = (location.pathname.match(/(pictures|all)(\.html)?$/)?.[1] ?? 'index') + '.html', bar = document.createElement('div');
    bar.className = 'viewer'; bar.setAttribute('role', 'region'); bar.setAttribute('aria-label', 'Mockup panel');
    bar.innerHTML = GROUPS.map(([name, k, list]) => `<div role="group" aria-label="${name}"><span>${name}</span>${list.map(([v, t]) => `<button data-k="${k}" data-v="${v}" aria-pressed="${(k === 'page' ? here : get(k)) === v}">${t}</button>`).join('')}</div>`).join('');
    document.body.prepend(bar);
    bar.onclick = e => { const b = e.target.closest('button'); if (!b) return; const {k, v} = b.dataset; if (k === 'page') return void (location = v); sessionStorage.setItem('v291' + k, v); location = location.pathname; };
  });
  return {get, isDark};
})();
document.head.insertAdjacentHTML('beforeend', `<style>.viewer{position:relative;z-index:9;display:flex;flex-wrap:wrap;gap:6px 14px;justify-content:center;padding:6px 10px;background:#fff;color:#17171C;border-bottom:1px solid #80808C;font:500 13px/1 -apple-system,system-ui,sans-serif}.viewer div{display:flex;align-items:center;gap:4px}.viewer span{color:#54545F}.viewer button{min-height:44px;padding:0 10px;border:1px solid #80808C;border-radius:8px;background:none;font:inherit;color:inherit;cursor:pointer}.viewer [aria-pressed=true]{background:#17171C;color:#fff}.viewer :focus-visible{outline:3px solid #1E4AC9;outline-offset:1px}@media (max-width:700px){.viewer{flex-wrap:nowrap;justify-content:flex-start;overflow-x:auto}.viewer div{flex:none}}</style>`);
