# Clip Extension For Quarto

Show a short screencast in a Quarto document without losing readers who can't see it, don't want motion, or read it on paper.
The `clip` shortcode writes a native video with its controls and a text alternative, and it uses the cover image in formats that can't play video.

## Installation

```bash
quarto add mcanouil/quarto-clip@0.0.0
```

This will install the extension under the `_extensions` subdirectory.

If you are using version control, you will want to check in this directory.

## Documentation

The full documentation lives at <https://m.canouil.dev/quarto-clip/>: every option, the accessibility rules, the output of each format, the sidecar file, and the known limitations.

[`example.qmd`](example.qmd) is a short, standalone starting point you can copy.

HTML pages, websites and Reveal.js decks get the video.
Typst, LaTeX, Word, PowerPoint and the other formats get the cover image, linked to the clip online when you give a link.

## Licence

[MIT](https://github.com/mcanouil/quarto-clip?tab=MIT-1-ov-file#readme).
