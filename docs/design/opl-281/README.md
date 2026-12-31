# OPL-281: the app from the keyboard

Open `index.html`: a live phone, press the button and then Tab. The panel at the top is not a part of the app: theme, large text, and `all.html` with the ring in every kind of place.

- `app/focus.css`: the ring. Three places for it: around a shape, inside a touch area, a row in a card.
- `app/focus.js`: where the focus goes after an answer, on a new screen and on the way back; scrolling clear of the menu. In the app Flutter does this.
- `app/`, the rest: an earlier prototype that stands in for the app, only in English, as the demo.
- `viewer.js`, `page.css`: the panel and the page, only for the mockup.
