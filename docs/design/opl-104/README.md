# OPL-104: README on GitHub and the app icon

Open `index.html`. Three pages: the README as GitHub shows it, three variants of the icon, the picture for links. Nothing here goes to `main` before the owner approves it.

## Files

- `copy.js`: the text of the README, `T(english, russian)`. English gets published, Russian is only for reading before approval. Also `ALT` (descriptions of the pictures) and `ABOUT` (description and topics of the repository).
- `mark.js`: every drawing as SVG: `icon(variant, light | dark | tint | mono)`, `banner(dark)`, `social()`. The blot is the contour from `app/ink.js`, so the icon and the app cannot drift apart.
- `page.js`, `page.css`: the page around them. `.gh` imitates GitHub and has its own colours; everything else uses `app/tokens.css`.
- `app/`: the prototype of the app, moved from OPL-95. `?shot=1` shows only the phone, without motion, with English and German translations.

## Pictures of the README

| Picture | Shown at | Export | Files in `assets/brand/` |
|---|---|---|---|
| Banner | full width, 830 on a computer | 1660 x 620 | light and dark |
| Three steps | 248 x 436 each | x3 | light and dark for each |
| What's inside | full width | 2490 x 1200 | light and dark |
| Picture for links | set in the repository settings | 1280 x 640 | one |

Each picture with two themes is a `<picture>` with a `prefers-color-scheme: dark` source. The three steps are separate images with a fixed width in one centred paragraph: three in a row on a computer, one under another on a phone. Screens in the pictures are from the prototype; real ones replace them when the look of 0.1 is final.

## Icon

The drawing is 120 x 120 without rounded corners, the system cuts them.

- iPhone: light, dark and one-colour (grey drawing, the system tints it), 1024 x 1024 each.
- Android: adaptive icon. The visible part of the 108 dp layer is 72 dp, the drawing fits it without scaling; the background is a separate layer. One-colour: a single flat shape with cut-outs.
