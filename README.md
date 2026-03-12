<table>
  <tr>
    <td>
      <img width="128px" src="./logo.png" alt="PandaPaste logo" />
    </td>
    <td>
      <a href="https://github.com/true1ck/pandapaste/releases/download/v3.0.1/PandaPaste-3.0.1.zip">
        <img alt="Download PandaPaste" src="https://img.shields.io/badge/Download-PandaPaste%20for%20macOS-2ea44f?style=for-the-badge" />
      </a>
    </td>
  </tr>
</table>

# PandaPaste

PandaPaste is a macOS clipboard manager built for fast recall and reuse of everything you copy. It keeps text, images, screenshots, rich content, and files in one searchable history, then helps you act on them quickly.

## Features

* Fast clipboard history with keyboard-first navigation
* OCR for screenshots and image clipboard items
* Search across copied text, OCR text, source app, dates, and item types
* Favorites and pinned items for clips you reuse often
* History insights for most-used clips, repeated copies, and clipboard streaks
* Native macOS UI with a lightweight menu bar workflow

## Install

Download the latest build from the [releases](https://github.com/true1ck/pandapaste/releases/latest) page.

## Usage

1. Press <kbd>SHIFT (⇧)</kbd> + <kbd>COMMAND (⌘)</kbd> + <kbd>C</kbd> to open PandaPaste, or click its icon in the menu bar.
2. Search for a past clipboard item.
3. Press <kbd>ENTER</kbd> or click an item to copy it.
4. If `Paste Automatically` is enabled, clicking an item pastes it directly into the active app.
5. Open the side preview to inspect image content, OCR text, favorites, and history insights.
6. Star important items to add them to `Favorites`.

## Advanced

You can temporarily disable clipboard capture:

```sh
defaults write com.true1ck.PandaPaste ignoreEvents true
defaults write com.true1ck.PandaPaste ignoreEvents false
```

You can ignore only the next copy:

```sh
defaults write com.true1ck.PandaPaste ignoreOnlyNextEvent true
```

## FAQ

### Why doesn't it paste when I select an item in history?

1. Make sure `Paste Automatically` is enabled in Preferences.
2. Make sure `PandaPaste` is enabled in `System Settings > Privacy & Security > Accessibility`.

### Does PandaPaste support screenshots and OCR?

Yes. When you open the preview for an image or screenshot item, PandaPaste extracts readable text and lets you copy it directly from the side panel.

## License

This project is distributed under the [MIT](./LICENSE) license and includes work derived from Maccy.
