# OPL-263: continue the dialogue, hear a tapped word, the question about several words

Open `index.html`. The first screen is the start of the main path: press the speaker, tap a highlighted word, press "Continue". The panel beside the phone switches how the voice answers and whether the question is still to be asked.

New code is in `resume.js`: screens, texts (pairs `T(en, ru)`) and `Rest`, the place where the reading stopped. The sounding line, the page that follows it and "Go to current line" are in `follow.js` (OPL-204). Everything else comes from earlier tasks.

- "Continue" stands where "Go to current line" stands. The two are never there together.
- While there is a place to go on from, the speaker in the top bar says "From the start", and the line keeps its frame without the face.
- No new tokens.
