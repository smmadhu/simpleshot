# SimpleShot

**Fast, private screenshots and screen recordings for macOS.**
One shortcut, no account, no upgrade prompts, and nothing ever leaves your Mac.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

![SimpleShot demo](docs/demo.gif)

| Command palette | Copy text (OCR) | Annotations |
| --- | --- | --- |
| ![Command palette](docs/command-palette.png) | ![OCR mode](docs/ocr-mode.jpg) | ![Selection and annotations](docs/overlay.jpg) |

## Highlights

- **Capture anything:** drag an area or click a window, with a pixel magnifier
  for exact edges.
- **Annotate quickly:** arrows, shapes, pen, highlighter, and text, in a clean
  or hand-drawn sketch style.
- **Hide sensitive information:** blur, pixelate, or black out any area.
- **Copy text from the screen:** on-device OCR that also reads QR codes and
  barcodes.
- **Record video or GIF:** record any area or window to MP4, or to a looping
  GIF that is ready to share.
- **Scrolling screenshots:** capture content that is taller than your screen.
- **Private by design:** works offline and needs only Screen Recording
  permission.

## Install

### Download

A ready-to-use app will be available from the
[Releases](https://github.com/smmadhu/simpleshot/releases) page. Download it,
move **SimpleShot** to your Applications folder, and open it.

If macOS says the app can't be opened because it can't be verified, open
**System Settings → Privacy & Security**, scroll down, and click **Open
Anyway** next to SimpleShot.

### Build from source

Requires macOS 14 or later and Xcode 16 or later (Swift 6).

```sh
git clone https://github.com/smmadhu/simpleshot.git
cd simpleshot
./build.sh --open
```

This builds the app, installs it to `~/Applications/SimpleShot.app`, and opens
it.

### Allow Screen Recording

The first time you open SimpleShot, macOS asks for Screen Recording access.

1. Open **System Settings → Privacy & Security → Screen & System Audio
   Recording** and turn on **SimpleShot**.
2. When macOS asks, choose **Quit & Reopen**.

If access is missing later, choose **Enable Screen Recording…** from the
SimpleShot menu-bar menu.

## Quick start

1. Press **⌥⇧S** anywhere.
2. Choose an action from the command palette.
3. Click a window or drag an area. For a screenshot, press **Return** to copy
   it.

SimpleShot runs in the menu bar (camera icon) and has no Dock icon or main
window.

## Features

| Action | How | Result |
| --- | --- | --- |
| Screenshot | **Screenshot capture**, select, `Return` | Image on the clipboard; `⌘S` saves a PNG |
| Copy text | **OCR**, select | Text and QR code or barcode contents on the clipboard |
| Video | **Video capture**, select, **Record** | MP4 saved to your save folder |
| GIF | **GIF capture**, select, **Record GIF** | Looping GIF saved to your save folder, up to 45 seconds |
| Scrolling screenshot | **Scroll capture**, select, scroll, **Finish** | Tall image on the clipboard |

### Command palette

Press the shortcut to open a small palette next to the pointer. Click an
action, use ↑/↓ and `Return`, or start typing to search. `Esc` closes it.

### Capture

- Click a window to capture all of it, or drag to select an area.
- Move the selection by dragging it, resize it with its handles, or nudge it
  with the arrow keys.
- A magnifier with a pixel grid appears while you drag, for exact edges.

### Annotate

- Arrow, line, rectangle, circle, pen, highlighter, and text.
- Seven colors, three stroke widths, and solid, dashed, or dotted lines.
- Click any annotation to select and move it. Drag the end handles of an
  arrow or line to reshape it, or its middle handle to curve it.
  Double-click text to edit it, and drag its side handles to resize it.
- **Sketch style** (on by default) gives a hand-drawn look with a handwritten
  font.

### Hide sensitive information

Use the Redact tool to blur, pixelate, or cover an area with solid black.

### Copy text (OCR)

Select an area and its text is copied straight away. QR codes and barcodes are
read too. A short message shows what was copied. Text recognition runs
entirely on your Mac using Apple's Vision framework.

### Record video and GIFs

Select an area or window and press **Record**. Stop with the **Stop** button,
the menu-bar menu, or the shortcut. The file is saved to your save folder
(Desktop by default), and a link to it is copied to the clipboard. GIF
recording stops by itself after 45 seconds.

### Scrolling screenshots

Select the scrolling area, then scroll down (or up) yourself. SimpleShot joins
the frames into one tall image. Press **Finish** to copy it, or **Cancel** to
discard it.

## Keyboard shortcuts

While selecting and annotating:

| Key | Action |
| --- | --- |
| `V` | Select and move |
| `A` | Arrow |
| `L` / `R` / `O` | Line / rectangle / circle |
| `S` | Switch between shapes |
| `P` | Pen |
| `H` | Highlighter |
| `T` | Text (`⇧Return` adds a line) |
| `B` | Blur, pixelate, or redact |
| `D` | Change line style (or redaction style) |
| `1`–`7` | Colors |
| `[` / `]` | Thinner / thicker line |
| `⌘Z` | Undo |
| `Return` / `⌘C` | Copy |
| `⌘S` | Save as PNG |
| `Delete` | Delete the selected annotation |
| Arrow keys | Move the selection (`⇧` for 10 points) |
| `Esc` | Deselect, or cancel |

## Privacy

- SimpleShot makes no network connections and has no account, analytics, or
  tracking.
- Text recognition runs on your Mac.
- Images go only to your clipboard or the save folder you choose.
- It needs only Screen Recording permission. It does not use Accessibility or
  automation permissions.

## Limitations

- Captures one display at a time: the one under the pointer.
- Video and GIF recordings have no sound.
- GIFs are limited to 45 seconds, 10 or 15 fps, and 960 pixels on the longest
  side.
- Scrolling screenshots work vertically only, and copy to the clipboard
  without an annotation step.

## Development

| Command | What it does |
| --- | --- |
| `./build.sh` | Release build, installed to `~/Applications/SimpleShot.app` |
| `./build.sh --debug` | Debug build |
| `./build.sh --open` | Install, then reopen the app |
| `swift test --scratch-path ~/Library/Developer/SimpleShot/test-build` | Run the unit tests |

Build products live in `~/Library/Developer/SimpleShot`, outside the
repository.

Rebuilding a development copy changes its signature, so macOS may ask for
Screen Recording access again. If it refuses to turn access back on, run
`tccutil reset ScreenCapture app.simpleshot.SimpleShot` and grant it again.

## License

SimpleShot is released under the [MIT License](LICENSE).

The bundled handwriting fonts (Virgil, Patrick Hand, Architects Daughter,
Handlee, and Caveat) are redistributed unmodified under the SIL Open Font
License 1.1. See [Resources/Fonts/LICENSES.md](Resources/Fonts/LICENSES.md).
