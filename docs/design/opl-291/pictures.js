// Every picture twice: as large as it gets, and as small as people meet it.
const fig = (html, note, width, cls = '') => `<figure style="width:min(100%,${width}px)"><div class="${cls}">${html}</div><figcaption>${note}</figcaption></figure>`;
const frame = (src, w, h, title) => `<div class="scaled" data-w="${w}" data-h="${h}"><iframe src="${src}" width="${w}" height="${h}" title="${title}" tabindex="-1" scrolling="no"></iframe></div>`;
const link = () => frame('link.html', 1200, 630, ALT.link), card = s => `<div class="scaled">${s}</div>`;
document.getElementById('out').innerHTML = `<h1>Pictures with the new slogan</h1>
<h2>Top of the README: banner-light.png and banner-dark.png</h2>
<div class="row">${fig(Mark.banner(false), 'On a computer, 830 wide, light', 862, 'gh')}${fig(Mark.banner(false), 'On a phone 360 wide', 328, 'gh')}</div>
<div class="row">${fig(Mark.banner(true), 'On a computer, 830 wide, dark', 862, 'gh dark')}${fig(Mark.banner(true), 'On a phone 360 wide', 328, 'gh dark')}</div>
<h2>A link to the site: link.png</h2>
<div class="row">${fig(link(), 'Large card', 780)}${fig(link(), 'Small card in a chat', 300)}</div>
<h2>A link to the repository: social.png</h2>
<div class="row">${fig(card(Mark.social()), 'Large card', 780)}${fig(card(Mark.social()), 'Small card in a chat', 300)}</div>`;
fit();
