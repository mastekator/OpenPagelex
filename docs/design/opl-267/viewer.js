// The panel of the mockup, not a part of the site. A choice lives in this tab, so it stays from page to page. Frames of the gallery get theirs in the address (bare=1).
const Viewer = (() => {
  const url = new URLSearchParams(location.search), bare = url.has('bare'), root = document.documentElement, dark = matchMedia('(prefers-color-scheme:dark)');
  const get = k => url.get(k) ?? (bare ? null : sessionStorage.getItem('v267' + k)) ?? '', theme = () => get('theme');
  const paint = () => {
    const t = theme() || (dark.matches ? 'dark' : 'light'); root.dataset.theme = t; root.style.fontSize = get('big') ? '212.5%' : '';
    document.querySelectorAll('source[media]').forEach(s => s.media = theme() ? (t === 'dark' ? 'all' : 'not all') : '(prefers-color-scheme: dark)');
  };
  if (url.has('nojs')) delete root.dataset.js;
  paint(); dark.addEventListener('change', paint);
  const GROUPS = [['Screens','page',[['index.html','One screen'],['all.html','All screens']]], ['Theme','theme',[['','System'],['light','Light'],['dark','Dark']]], ['Text','big',[['','Normal'],['1','200%']]], ['When you press','load',[['','It opens'],['slow','Slow'],['fail','Fails']]]];
  addEventListener('DOMContentLoaded', () => {
    paint();
    if (bare || self !== top) return;
    const bar = document.createElement('div'), here = /\/all(\.html)?$/.test(location.pathname) ? 'all.html' : 'index.html'; bar.className = 'viewer'; bar.setAttribute('role', 'region'); bar.setAttribute('aria-label', 'Mockup panel');
    bar.innerHTML = GROUPS.map(([name, k, list]) => `<div role="group" aria-label="${name}"><span>${name}</span>${list.map(([v, t]) => `<button data-k="${k}" data-v="${v}" aria-pressed="${(k === 'page' ? here : get(k)) === v}">${t}</button>`).join('')}</div>`).join('');
    document.body.prepend(bar); const size = () => root.style.setProperty('--bar', bar.offsetHeight + 'px'); size(); addEventListener('resize', size);
    bar.onclick = e => { const b = e.target.closest('button'); if (!b) return; const {k, v} = b.dataset; if (k === 'page') return void (location = v); sessionStorage.setItem('v267' + k, v); location = location.pathname; };
  });
  return {get, theme, bare, url};
})();
const demoUrl = () => 'demo.html' + (Viewer.bare ? location.search : '');
if (Viewer.get('press')) addEventListener('load', () => document.getElementById('start')?.click());
document.head.insertAdjacentHTML('beforeend', `<style>.viewer{position:relative;z-index:9;display:flex;flex-wrap:wrap;gap:6px 14px;justify-content:center;padding:6px 10px;background:#fff;color:#17171C;border-bottom:1px solid #80808C;font:500 13px/1 -apple-system,system-ui,sans-serif}.viewer div{display:flex;align-items:center;gap:4px}.viewer span{color:#54545F}.viewer button{min-height:32px;padding:0 9px;border:1px solid #80808C;border-radius:8px;background:none;font:inherit;color:inherit;cursor:pointer}.viewer [aria-pressed=true]{background:#17171C;color:#fff}.viewer :focus-visible{outline:3px solid #1E4AC9;outline-offset:1px}[data-theme=dark] .viewer{background:#2C2C33;color:#F4F4F7}[data-theme=dark] .viewer span{color:#B9B9C4}[data-theme=dark] .viewer [aria-pressed=true]{background:#F4F4F7;color:#17171C}@media (max-width:700px){.viewer{flex-wrap:nowrap;justify-content:flex-start;overflow-x:auto}.viewer div{flex:none}}</style>`);
