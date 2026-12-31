# Changelog

## Unreleased

- fix: A clip with a problem, such as a missing file, no longer makes Quarto 2 end with an error. Both versions of Quarto now show a warning and write the page without the clip. This also applies to `strict`. (#11)

## 0.1.4 (2026-12-29)

- fix: The example and the documentation now render on Quarto 2, which stops with a parse error when a flag comes after a named option or when a percentage has no quotation marks.

## 0.1.3 (2026-12-23)

- fix: Remove a symbolic link from the release archive, because some installers refuse an archive that holds one.

## 0.1.2 (2026-12-23)

- fix: A `clip` call in error, written in a paragraph of its own, no longer shows `?lua-shortcode` on Quarto 2.

## 0.1.1 (2026-12-14)

- docs: Give the survey clip of the documentation site an accessible name and description. (#3)

## 0.1.0 (2026-12-12)

### New Features

- feat: Initial release.
