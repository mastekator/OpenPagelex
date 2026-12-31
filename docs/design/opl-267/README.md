# OPL-267: the project site with a live demo

Open `index.html`: it is the page itself, press "Try the demo". The panel at the top is not a part of the site: theme, text 200%, what happens after the press, and `all.html` with every state side by side.

- `index.html`, `site.css`, `site.js`: the page. Colours, fonts and corners come from `app/tokens.css`, the same names as in the app.
- `demo.html`, `demo.js`: loading, slow, failed, no JavaScript. The same page opens inside the drawn phone on a computer and whole on a phone.
- `art.svg`: the blots, drawn by the same formulas as in the app.
- `og.html`: the picture of the link, 1200 x 630. Take a screenshot of `.og`.
- `app/`: an earlier prototype that stands in for the app. The real demo is built from the code of the app. `app/demo.js` holds the message "This part is in the app".
- `viewer.js`: the panel, only for the mockup.
