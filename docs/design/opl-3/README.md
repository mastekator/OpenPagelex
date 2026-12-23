# OPL-3: MVP screens

Clickable HTML prototype, iPhone size (393 x 852; narrower windows shrink the phone, down to 320).
`index.html` opens the start of the main flow, the Today screen, in Russian.

The viewer panel at the top is not part of the design. It switches one screen / all screens, theme
(System, Light, Dark), language (RU, EN) and text size (regular, large = 1.5). The choice is kept in
the address, so it survives navigation and can be shared as a link.

The last two gallery groups show the same screens with edge data: a 40-letter word without spaces, and
an 80-character phrase with four hint languages, including Arabic and Japanese.

- `tokens.css`: every visual value. The Flutter theme file uses the same names.
- `app.css`: components, built from tokens only (apart from the device frame and the fake page).
- `screens.js`: screens and all interface copy as `T(english, russian)` pairs.
- `fonts/`: Literata, SIL Open Font License (`OFL.txt`).

Rules that carry the design:

1. Typeface shows the language role: the learned language is always set in Literata (`--word-*`), everything else in the system font. Scripts Literata lacks fall back to the system font.
2. Yellow is the paper slip. It covers an answer (`--strip`) or marks a lesson word in a text (`--mark`), and holds today's cards. It is never used for warnings or buttons.
3. The answer appears exactly where the slip was. The question does not move.

All words, pages and names are invented. "Example AI" and "model-1" are placeholders until the ADR.

## Style directions

`styles.html` (with `styles.css` and `styles.js`) compares three directions side by side: five phones each
(Today, question, correct, mistake, words) in light and dark. Every phone is clickable. Its viewer panel also
switches the direction, edge data and a 320 pt width. The screens in `index.html` keep the old look until one
direction is chosen. Fonts: Unbounded, Shantell Sans, Yeseva One, all under the SIL Open Font License.
