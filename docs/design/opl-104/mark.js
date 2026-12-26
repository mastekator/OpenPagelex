// Still pictures made of the ink of the app: the three icon variants, the banner, the picture for links. Everything is SVG built from the contour in app/ink.js.
const Mark = (() => {
  const f = n => +n.toFixed(2), TAU = Math.PI * 2;
  const SKY = {bg:['#D6F1FF','#A9DDFB'], blot:'#2F66F6', lo:'#1B45BE', page:'#FFFFFF', shade:'#CFE0FB', face:'#1B0A2A', shine:'#FFFFFF', cheek:'#FF7FB2', tongue:'#FF8FA8', cover:'#FF7B2E', coverLo:'#D95200', line:'#9DB6EA', mark:'#FFDF85'};
  const NIGHT = {...SKY, bg:['#26348A','#101744'], blot:'#5A86FA', lo:'#3560DC', page:'#F3F6FF', shade:'#B9C7F2'};
  // colours of a system tint: the drawing is grey, the phone colours it by brightness
  const mix = (a, b, k) => '#' + [1, 3, 5].map(i => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - k) + parseInt(b.slice(i, i + 2), 16) * k).toString(16).padStart(2, '0')).join('');
  const tinted = t => ({bg:['#2B2B30','#0E0E11'], blot:mix('#000000', t, .8), lo:mix('#000000', t, .52), page:mix(t, '#FFFFFF', .55), shade:t, face:'#0E0E11', shine:mix(t, '#FFFFFF', .7), cheek:mix('#000000', t, .52), tongue:t, cover:mix('#000000', t, .52), coverLo:mix('#000000', t, .34), line:t, mark:t});

  const closed = pts => { const n = pts.length, m = (a, b) => `${f((a[0] + b[0]) / 2)} ${f((a[1] + b[1]) / 2)}`; return `M${m(pts[n - 1], pts[0])}` + pts.map((p, i) => `Q${f(p[0])} ${f(p[1])} ${m(p, pts[(i + 1) % n])}`).join('') + 'Z'; };
  const pose = (name, more) => ({...Ink.POSE[name], ...more});
  const body = (p, C, phase = 0, mono) => {
    const o = Ink.outline(p, phase), n = o.length, A = 12, B = n - 12, m = (a, b) => `${f((a[0] + b[0]) / 2)} ${f((a[1] + b[1]) / 2)}`;
    let belly = `M${f(o[A][0])} ${f(o[A][1])}`; for (let i = A + 1; i < B; i++) belly += `Q${f(o[i][0])} ${f(o[i][1])} ${m(o[i], o[i + 1])}`; belly += `L${f(o[B][0])} ${f(o[B][1])}Q0 ${f(Math.max(o[A][1], o[B][1]) + 62)} ${f(o[A][0])} ${f(o[A][1])}Z`;
    return `<path d="${closed(o)}" fill="${C.blot}"/>` + (mono ? '' : `<path d="${belly}" fill="${C.lo}"/>`);
  };
  const shine = C => `<path d="M-38-8Q-34-20-25-27" fill="none" stroke="${C.shine}" stroke-width="5.5" stroke-linecap="round"/>`;
  const smile = (p, C, y = p.my) => {
    const w = p.mw, o = p.open, sag = 6 - 3 * Math.min(1, o / 15);
    return (o > 1 ? `<path d="M${-w} ${y}Q0 ${y + sag} ${w} ${y}Q${f(w * .85)} ${y + 5 + o} 0 ${y + 5 + o}Q${f(-w * .85)} ${y + 5 + o} ${-w} ${y}Z" fill="${C.face}"/>${o > 7 ? `<ellipse cy="${f(y + 2.5 + o * .8)}" rx="${f(w * .48)}" ry="${f(o * .17)}" fill="${C.tongue}"/>` : ''}` : '') + `<path d="M${-w} ${y}Q0 ${f(y + sag * 1.6)} ${w} ${y}" fill="none" stroke="${C.face}" stroke-width="3.4" stroke-linecap="round"/>`;
  };
  const eyes = (p, C, gx = .2, gy = 0) => [-1, 1].map(m => { const x = m * p.gap, r = p.er; return p.lid > .3
    ? `<circle cx="${x}" cy="${p.ey}" r="${r}" fill="${C.shine}"/><circle cx="${f(x + r * gx)}" cy="${f(p.ey + r * gy)}" r="${f(r * .55)}" fill="${C.face}"/>`
    : `<path d="M${x - r} ${f(p.ey + r * .45)}Q${x} ${f(p.ey - r * 1.5)} ${x + r} ${f(p.ey + r * .45)}" fill="none" stroke="${C.face}" stroke-width="${f(r * .46)}" stroke-linecap="round"/>`; }).join('');
  const cheeks = (p, C) => [-1, 1].map(m => `<ellipse cx="${m * (p.gap + p.er + 4)}" cy="${f(Math.max(p.ey + p.er * .9, p.my))}" rx="6" ry="4" fill="${C.cheek}"/>`).join('');
  const blot = (name, C, o = {}) => { const p = pose(name, o.pose); return body(p, C, o.phase) + shine(C) + (p.blush ? cheeks(p, C) : '') + eyes(p, C, o.gx, o.gy) + smile(p, C); };
  const drops = (list, C) => list.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${C.blot}"/>`).join('');

  /* ---------- the open book: x to both sides of the spine, 100 units each ---------- */
  const PAGE = 'M0-15C-20-34-66-34-92-22L-100 24C-70 12-22 12 0 30Z';
  const mirrored = s => `<g>${s}</g><g transform="scale(-1 1)">${s}</g>`;
  const book = (C, lines) => {
    const row = (y, a, b, col, w) => `<path d="M${-a} ${f(y - 3 + (a > 60 ? 1 : 0))}Q${-(a + b) / 2} ${f(y - 7)} ${-b} ${f(y + 2 + (60 - b) * .1)}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linecap="round"/>`;
    return `<path d="M0-6C-20-24-70-26-98-16L-107 35C-74 24-22 24 0 42 22 24 74 24 107 35L98-16C70-26 20-24 0-6Z" fill="${C.coverLo}"/><path d="M0-10C-20-28-70-30-97-20L-105 30C-74 18-22 18 0 36 22 18 74 18 105 30L97-20C70-30 20-28 0-10Z" fill="${C.cover}"/>`
      + mirrored(`<path d="${PAGE}" fill="${C.page}"/>${lines ? "" : `<path d="M0-15C-7-21-15-26-24-28L-26 16C-15 18-7 23 0 30Z" fill="${C.shade}" opacity=".55"/>`}${lines ? row(-10, 82, 42, C.line, 3) + row(0, 84, 58, C.mark, 6) + row(10, 86, 40, C.line, 3) : ''}`);
  };

  /* ---------- icons, 120 x 120, the corners are cut by the system ---------- */
  // a: the whites of the eyes are the two pages of an open book
  const bookEyes = (C, cut) => {
    const page = 'M-1.2-16C-8-27-25-31-37-27Q-39-26-39-23L-39 4Q-39 7-36 6.500C-25 4-9 7-1.2 18Z';
    return (cut ? '' : mirrored(`<path d="M0-12C-8-24-26-29-40-26Q-43.500-25-43.500-21L-43.500 8Q-43.500 12.500-39 12C-26 10-9 13 0 24.500Z" fill="${C.cover}"/>`)) + mirrored(`<path d="${page}" fill="${C.page}"/>${cut ? '' : `<path d="M-1.2-16C-4-20.500-8-24-12-26.500L-12 8.500C-8 10.500-4 13.500-1.2 18Z" fill="${C.shade}"/>`}`) + [-1, 1].map(m => `<circle cx="${m * 21 + 1.5}" cy="-10" r="8" fill="${C.face}"/>${cut ? '' : `<circle cx="${m * 21 + 4.5}" cy="-13" r="2.600" fill="${C.shine}"/>`}`).join('');
  };
  const SPLASH = [[-48,-46,6],[50,-44,4.5],[47,48,5.5],[-49,46,4]];
  const V = {
    a:{
      art:C => `<g transform="translate(60 64) scale(.9)">${body(pose(''), C)}${bookEyes(C)}${smile({mw:9, open:0}, C, 30)}</g>`,
      mono:(c, b) => { const C = {blot:c, page:b, face:c, shine:b}; return `<g transform="translate(60 64) scale(.9)">${body(pose(''), C, 0, 1)}${bookEyes(C, 1)}<path d="M-9 29Q0 38 9 29" fill="none" stroke="${b}" stroke-width="4" stroke-linecap="round"/></g>`; }
    },
    b:{
      art:C => `<g transform="translate(60 52) scale(.8)">${blot('', C, {pose:{er:13, gap:16, ey:-6, my:16, mw:9}, gx:0, gy:.2})}</g><g transform="translate(60 90) scale(.46 .58)">${book({...C, line:C.line}, 0)}</g>`,
      mono:(c, b) => { const C = {blot:c, page:b, face:c, shine:b}, p = pose('', {er:13, gap:16, ey:-6}); return `<g transform="translate(60 52) scale(.8)">${body(p, C, 0, 1)}${eyes(p, C, 0, .2)}</g><g transform="translate(60 90) scale(.46 .58)">${mirrored(`<path d="${PAGE}" fill="${c}" stroke="${b}" stroke-width="9" stroke-linejoin="round"/>`)}</g>`; }
    },
    c:{
      art:C => `<g transform="translate(60 61) scale(.76)">${drops(SPLASH, C)}${blot('good', C, {phase:.4})}</g>`,
      mono:(c, b) => { const C = {blot:c, face:b, shine:b, tongue:c, lo:c, cheek:c}, p = pose('good'); return `<g transform="translate(60 61) scale(.76)">${drops(SPLASH, C)}${body(p, C, .4, 1)}${eyes(p, C)}${smile({...p, open:14}, C)}</g>`; }
    }
  };
  const BG = {a:{}, b:{bg:['#FFD27A','#FFAE1F']}, c:{bg:['#FF9A55','#FF7426'], cheek:'#FF9CC4'}};
  let uid = 0;
  const icon = (v, mode = 'light', o = {}) => {
    const id = 'g' + ++uid, box = o.box || '0 0 120 120';
    if (mode === 'mono') return `<svg viewBox="${box}" aria-hidden="true"><rect width="120" height="120" fill="${o.bg}"/>${V[v].mono(o.fg, o.bg)}</svg>`;
    const C = mode === 'tint' ? tinted(o.tint) : mode === 'dark' ? NIGHT : {...SKY, ...BG[v]};
    return `<svg viewBox="${box}" aria-hidden="true"><defs><linearGradient id="${id}" x2="0" y2="1"><stop stop-color="${C.bg[0]}"/><stop offset="1" stop-color="${C.bg[1]}"/></linearGradient></defs><rect width="120" height="120" fill="url(#${id})"/>${V[v].art(C)}</svg>`;
  };

  /* ---------- the scene of the banner: a blot climbs out of the textbook, "rain" falls in five languages ---------- */
  const word = (x, y, r, s, C, a = 0) => { const w = r * (s.length > 5 ? 1.2 : s.length > 4 ? 1.16 : 1); return `<g transform="translate(${x} ${y}) rotate(${a})"><path d="M0 ${f(-r * 1.5)}C${f(r * .28)} ${f(-r * .98)} ${w} ${f(-r * .55)} ${w} ${f(r * .12)}A${w} ${f(r * .9)} 0 0 1 ${-w} ${f(r * .12)}C${-w} ${f(-r * .55)} ${f(-r * .28)} ${f(-r * .98)} 0 ${f(-r * 1.5)}Z" fill="${C.f}"/><text transform="rotate(${-a})" y="${f(r * .3)}" text-anchor="middle" font-size="${f(r * (s.length > 5 ? .58 : s.length < 2 ? .9 : .64))}" fill="${C.t}">${s}</text></g>`; };
  const scene = (dark, k = 1) => {
    const C = dark ? NIGHT : SKY, B = {f:C.blot, t:'#FFFFFF'}, P = {f:'#FF7FB2', t:'#14204F'}, Y = {f:'#FFB52E', t:'#14204F'};
    return `<g transform="scale(${k})"><g transform="translate(0 168) scale(3.5)">${book(C, 1)}</g>
      <path d="M-176 190C-206 172-168 152-122 160-92 146 70 142 104 158 150 148 226 160 212 182 200 200 150 192 122 202 92 214 60 200 36 214 20 226-8 226-26 212-52 200-78 216-112 206-134 198-152 204-176 190Z" fill="${C.blot}"/><path d="M-158 181C-150 174-134 171-122 172" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" opacity=".85"/><circle cx="-232" cy="196" r="13" fill="${C.blot}"/><circle cx="246" cy="204" r="9" fill="${C.blot}"/>
      <g transform="translate(0 34) scale(2.75)">${blot('good', C, {pose:{egg:.9, arms:0, lid:1, er:12.5, gap:16, ey:-9, my:9, mw:13, open:13}, gx:.12, gy:-.3})}</g>
      ${word(-262, -92, 66, 'hujan', B, -10)}${word(-196, -226, 50, 'Regen', P, -6)}${word(222, -200, 62, 'lluvia', B, 8)}${word(300, -46, 50, 'pluie', Y, 12)}${word(30, -236, 40, '雨', Y, 2)}</g>`;
  };
  const bgOf = dark => dark ? ['#25337F','#17215C'] : ['#D3F0FF','#B4E3FD'];
  const banner = dark => { const [a, b] = bgOf(dark), id = 'b' + ++uid; return `<svg class="pic" viewBox="0 0 1660 620" role="img" aria-label="${ALT.banner}"><defs><linearGradient id="${id}" x2="0" y2="1"><stop stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs><path d="M58 8C420-6 1210 10 1590 6 1642 6 1654 40 1652 88 1656 260 1650 420 1654 540 1654 596 1624 614 1572 612 1180 620 480 608 76 614 24 614 6 586 8 530 2 380 12 210 6 76 6 30 20 8 58 8Z" fill="url(#${id})"/>
    <g fill="${dark ? '#F3F6FF' : '#14204F'}"><text x="88" y="296" font-size="126" font-weight="800" letter-spacing="-2">OpenPagelex</text><text font-size="62" font-weight="700"><tspan x="92" y="396">Learn a language</tspan><tspan x="92" y="474">from your own textbook</tspan></text></g><g transform="translate(1298 322)">${scene(dark, .88)}</g></svg>`; };
  const social = () => { const [a, b] = bgOf(0), id = 'b' + ++uid; return `<svg class="pic" viewBox="0 0 1280 640" role="img" aria-label="${ALT.social}"><defs><linearGradient id="${id}" x2="0" y2="1"><stop stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs><rect width="1280" height="640" fill="url(#${id})"/>
    <g fill="#14204F"><text x="60" y="250" font-size="84" font-weight="800" letter-spacing="-1">OpenPagelex</text><text font-size="46" font-weight="700"><tspan x="62" y="330">Learn a language</tspan><tspan x="62" y="388">from your own textbook</tspan></text></g><g transform="translate(944 338)">${scene(0, .8)}</g></svg>`; };
  // a character for the corner of a step picture
  const TONE = {blot:SKY, pink:{...SKY, blot:'#FF7FB2', lo:'#D9508A', cheek:'#D9508A'}, amber:{...SKY, blot:'#FFB52E', lo:'#DE8B00'}};
  const who = (tone, mood, o) => `<svg viewBox="-64 -64 128 128" aria-hidden="true">${blot(mood, TONE[tone], o)}</svg>`;
  const joy = () => `<svg viewBox="-90 -96 180 180" aria-hidden="true">${drops([[-74,-40,6],[-42,-74,4.5],[14,-85,6.5],[63,-62,5],[80,-10,4],[-80,14,3.5]], TONE.amber)}${blot('good', TONE.amber, {phase:4.2})}</svg>`;
  return {joy, icon, banner, social, who};
})();
