// A frame keeps its real size inside and is drawn smaller outside.
const fit = () => document.querySelectorAll('[data-w]').forEach(e => { const {w, h} = e.dataset, k = Math.min(1, e.clientWidth / w); e.firstElementChild.style.transform = `scale(${k})`; e.style.height = h * k + 'px'; });
addEventListener('resize', fit);
