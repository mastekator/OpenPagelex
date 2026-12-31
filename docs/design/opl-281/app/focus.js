// OPL-281: what the keyboard does in the mockup. The app gets the same from Flutter.
{
  const phone = () => document.querySelector('.phone'), still = new URLSearchParams(location.search);
  const onto = e => { e.focus({preventScroll:true}); clear(e); }, clear = e => { const c = e.closest('.scroll'); if (!c) return; // 20 px clear of the bar and of the menu; what is higher than the room shows its beginning
    const r = e.getBoundingClientRect(), top = phone().querySelector('.top')?.getBoundingClientRect().bottom ?? 0, low = Math.min(...[...phone().querySelectorAll('.dock,.tabs,footer')].map(x => x.getBoundingClientRect().top), innerHeight);
    if (r.height + 40 > low - top) c.scrollTop += r.top - top - 20; else if (r.bottom + 20 > low) c.scrollTop += r.bottom + 20 - low; else if (r.top - 20 < top) c.scrollTop -= top - r.top + 20; };
  addEventListener('keyup', e => { if (e.key === 'Tab' && document.activeElement.closest('.scroll')) onto(document.activeElement); });
  let byKey = false, left = [];
  addEventListener('pointerdown', () => byKey = false, true);
  addEventListener('keydown', e => { byKey = true; if (e.repeat && (e.key === 'Enter' || e.key === ' ')) e.preventDefault(); }, true); // a held key presses once
  addEventListener('keydown', e => { const w = document.querySelector('[data-inapp]'); if (!w || e.key !== 'Tab') return; // round and round inside the window
    const l = [...w.querySelectorAll('button')], i = l.indexOf(document.activeElement); e.preventDefault(); l.at(e.shiftKey ? (i < 1 ? -1 : i - 1) : (i + 1) % l.length).focus(); });
  const screen = () => new URLSearchParams(location.search).get('screen');
  document.addEventListener('click', e => { const b = e.target.closest('button[data-go],a[data-go]'); if (!b || !byKey || b.closest('[data-inapp]')) return;
    const from = screen(), n = [...phone().querySelectorAll('button,a')].indexOf(b);
    setTimeout(() => { const to = screen(); if (to === from) return;
      const next = phone().querySelector('.dock:is(.good,.bad,.idk) .btn'), back = left.findIndex(x => x.to === to);
      if (next) return onto(next);                      // answered: on "Next"
      if (back >= 0) { const {n} = left[back]; left.length = back; return onto(phone().querySelectorAll('button,a')[n]); } // came back: on what was pressed
      left.push({to:from, n}); phone().tabIndex = -1; phone().focus({preventScroll:true}); }, 80); }, true);  // a new screen: from its beginning; caught before run.js changes the address
  if (still.get('fx')) { const mark = () => { if (document.querySelector('.ring281')) return; const e = [...document.querySelectorAll('.phone ' + still.get('fx'))].filter(x => x.offsetWidth)[+still.get('nth') || 0]; e.classList.add('ring281'); clear(e); };
    addEventListener('load', () => [0, 200, 600].forEach(t => setTimeout(mark, t))); } // some screens draw themselves twice
}
