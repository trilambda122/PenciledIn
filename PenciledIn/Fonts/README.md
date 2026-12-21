# Bundled fonts

Both typefaces are distributed under the SIL Open Font License, Version 1.1. Each licence file is bundled with the app beside its font. The licence was confirmed in each download on 2026-12-21.

| File | Typeface | Used for | Source | Licence file |
| --- | --- | --- | --- | --- |
| `BebasNeue-Regular.ttf` | Bebas Neue Regular | Headings | `ofl/bebasneue` in https://github.com/google/fonts | `BebasNeue-OFL.txt` |
| `Caveat-VariableFont_wght.ttf` | Caveat, variable weight | Short handwritten notes, at Bold | `ofl/caveat` in https://github.com/google/fonts | `Caveat-OFL.txt` |

Caveat is published only as a variable font. Bold is the 700 position on its weight axis, not a separate file. The file was renamed from `Caveat[wght].ttf` because brackets in file names are awkward for build tools; the font itself is unmodified.

The fonts are registered through `UIAppFonts` in `Info.plist` and used through `Font+PenciledIn.swift`.
