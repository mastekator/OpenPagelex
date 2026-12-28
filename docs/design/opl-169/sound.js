// Sounds of the scenes. Files are made by sounds/make.py. When each one starts is in PLAN, milliseconds from the first frame of the scene.
const Sound = (() => {
  const SETS = ['drops', 'notes'], FILES = ['correct-1', 'correct-2', 'correct-3', 'typo', 'mistake', 'skip', 'drops', 'finish', 'gather'];
  const PLAN = {
    launch:[['gather', 335]],             // 7 drops join from 340 to 620
    more:[['gather', 335]],               // 5 drops join from 320 to 620
    good:[['correct', 20]],               // with the hop and the splash
    typo:[['typo', 20]],                  // its second, small drop is at 280: the drop that jumps out
    bad:[['mistake', 20]],                // its second, small tone is at 420: the puddle gathers again
    idk:[['skip', 20]],                   // with the nod
    session:[['drops', 460]],             // four drops, 130 apart: each lands on the ground
    day:[['drops', 390], ['finish', 800]],// the ground is nearer; the jump
    perfect:[['finish', 20]],             // an exercise without mistakes
    result:[['drops', 0]]                 // an exercise with mistakes: a list, no blot on the screen
  };
  const STILL = {launch:[], more:[['gather', 0]], session:[['drops', 0]], day:[['finish', 0]]}; // Reduce Motion: the blot is in its final pose at once
  const CUT = .04, DUCK = .08; // seconds: a new sound replaces the old one, a word replaces a sound
  let set = SETS.includes(sessionStorage.getItem('set')) ? sessionStorage.getItem('set') : SETS[0], turn = 0, playing = [], touched = false, talk = null;
  // On an iPhone the page must be heard in silent mode too, or it seems broken. The app does the opposite: silent mode mutes these sounds
  try { navigator.audioSession.type = 'playback'; } catch {}
  const ctx = new (window.AudioContext || window.webkitAudioContext)(), bank = {};
  const load = s => bank[s] = bank[s] || Object.fromEntries(FILES.map(f => { const o = {}; fetch(`sounds/${s}/${f}.wav`).then(r => r.arrayBuffer()).then(b => ctx.decodeAudioData(b)).then(b => { o.b = b; if (s === set && typeof track === 'function') track(); }); return [f, o]; }));
  SETS.forEach(load);
  // a browser gives sound only after a touch
  for (const n of ['pointerdown', 'click', 'keydown']) addEventListener(n, () => { touched = true; if (ctx.state !== 'running') ctx.resume(); }, true);
  const hush = fade => { const t = ctx.currentTime; playing.forEach(p => { if (p.at > t) p.src.stop(); else { p.gain.gain.setValueAtTime(1, t); p.gain.gain.linearRampToValueAtTime(0, t + fade); p.src.stop(t + fade); } }); playing = []; };
  const start = ([name, ms]) => {
    if (name === 'correct') name += '-' + (turn = turn % 3 + 1); // three close versions in turn, so a hundred answers do not sound the same
    const b = bank[set][name].b; if (!b) return;
    const at = ctx.currentTime + ms / 1000 / Ink.rate, src = ctx.createBufferSource(), gain = ctx.createGain(); src.buffer = b; src.connect(gain).connect(ctx.destination); src.start(at);
    playing.forEach(p => { p.gain.gain.setValueAtTime(1, at); p.gain.gain.linearRampToValueAtTime(0, at + CUT); p.src.stop(at + CUT); });
    playing.push({src, gain, at, name}); src.onended = () => playing = playing.filter(p => p.src !== src);
  };
  let turnR = 0; const quiet = () => { turnR++; if (window.speechSynthesis) speechSynthesis.cancel(); };
  const talking = () => !!talk && speechSynthesis.speaking;
  return {
    get set() { return set; }, set set(v) { set = v; sessionStorage.setItem('set', v); },
    get on() { return sessionStorage.getItem('mute') !== '1'; }, set on(v) { sessionStorage.setItem('mute', v ? '' : '1'); if (!v) hush(CUT); },
    // a screen has opened: what has not started yet is cancelled, what rings may end. While a word is read, answers stay silent
    scene(name) {
      const t = ctx.currentTime; if (playing.some(p => p.name === 'gather')) hush(DUCK); playing.filter(p => p.at > t).forEach(p => p.src.stop()); playing = playing.filter(p => p.at <= t);
      const plan = Ink.still && STILL[name] || PLAN[name];
      if (plan && this.on && touched && !talking()) { hush(CUT); plan.forEach(start); }
    },
    quiet, PLAN, STILL, wave: f => bank[set][f === 'correct' ? 'correct-1' : f].b,
    // a whole text, reply by reply with a pause. The browser has one voice, the pitch stands for the second person
    async read(parts, end) {
      if (!touched || !window.speechSynthesis) return; hush(DUCK); const me = ++turnR, v = speechSynthesis.getVoices().find(v => /^id/.test(v.lang)) || null;
      for (const {t, pitch} of parts) { await new Promise(r => { const u = talk = new SpeechSynthesisUtterance(t); u.lang = 'id-ID'; u.voice = v; u.pitch = pitch; u.onend = r; u.onerror = r; speechSynthesis.speak(u); }); if (me !== turnR) return; await new Promise(r => setTimeout(r, 350)); if (me !== turnR) return; }
      talk = null; end();
    },
    speak(word) {
      if (!touched || !window.speechSynthesis) return; hush(DUCK); speechSynthesis.cancel();
      const u = talk = new SpeechSynthesisUtterance(word); u.lang = 'id-ID'; u.voice = speechSynthesis.getVoices().find(v => /^id/.test(v.lang)) || null;
      u.onend = u.onerror = () => { if (talk === u) talk = null; }; speechSynthesis.speak(u);
    }
  };
})();
