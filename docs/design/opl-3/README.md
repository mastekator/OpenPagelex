# OPL-3: MVP screens

Clickable HTML prototype, iPhone size (393 x 852). Open `index.html` for the gallery of all screens,
or one screen with `index.html?screen=today`.

| Parameter | Values |
|---|---|
| `screen` | screen id, shown next to its name in the gallery |
| `theme` | `light`, `dark` (default: system) |
| `lang` | `en` (default), `ru` |
| `scale` | Dynamic Type factor, for example `1.5` |

- `tokens.css`: every visual value. The Flutter theme file uses the same names.
- `app.css`: components, built from tokens only (apart from the device frame and the fake page).
- `screens.js`: screens and all interface copy as `T(english, russian)` pairs.
- `fonts/`: Literata, SIL Open Font License (`OFL.txt`).

Rules that carry the design:

1. Typeface shows the language role: the learned language is always set in Literata (`--word-*`), everything else in the system font. Scripts Literata lacks fall back to the system font.
2. Yellow is the paper slip. It covers an answer (`--strip`) or marks a lesson word in a text (`--mark`), and holds today's cards. It is never used for warnings or buttons.
3. The answer appears exactly where the slip was. The question does not move.

All words, pages and names are invented. "Example AI" and "model-1" are placeholders until the ADR.
