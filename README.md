# SimpleShot

A deliberately small macOS screenshot and screen-recording tool. No account, no
upgrade banner, no floating widget — just a shortcut, a command palette, a
selection, and your image on the clipboard.

![SimpleShot demo](docs/demo.gif)

*Command palette, Virgil sketch annotations, OCR, and GIF recording (with the 45 s limit) — shown on the built-in synthetic demo desktop.*

| Command palette | OCR mode | Selection & annotations |
| --- | --- | --- |
| ![Command palette](docs/command-palette.png) | ![OCR mode](docs/ocr-mode.jpg) | ![SimpleShot overlay](docs/overlay.jpg) |

## Features

- **Global shortcut** (default `⌥⇧S`) that can be changed in Settings.
- **Send Feedback…** in the menu-bar menu (after Settings) opens a short Google
  Form in your default browser.
- A compact **command palette** appears near the pointer with six actions:
  **Screenshot capture**, **Video capture**, **GIF capture**, **OCR**,
  **Scroll capture**, and **Settings**. Type to search, use ↑/↓ + Return, or
  click a row. Esc clears search, then closes it.
- Frozen-screen region selection with resize handles and drag-to-move.
- **Window hover:** the window under the pointer is highlighted; click to capture
  the whole window, or drag to select a region.
- **Magnifier loupe** while dragging/resizing, with a pixel grid and coordinates.
- A compact, contextual annotation bar: tools only, plus color/width/style
  controls when a drawing tool is active.
- Annotation tools: arrow, line, rectangle, circle, pen, highlighter, text, and
  blur/pixelate/redact.
- Seven colors, three stroke widths, and solid/dashed/dotted strokes.
- The highlighter honors the selected stroke width.
- **Text annotations:** pick the text tool, click inside the selection, and type.
  The editor is a transparent, single-line box by default; **Shift+Return** adds
  a line. Drag the dots on its sides to change width/height; use the toolbar
  button for font size.
- **Edit annotations:** new annotations are selected automatically and switch to
  the Select tool. Drag anywhere inside a shape, text box, or redaction to move
  it; drag near an arrow/line/pen stroke. A selected arrow or line shows three
  handles: the two end dots change length/direction, and the center dot bends
  the arrow into a curve. Drag the body to move it. Clicking an existing
  annotation selects it even while a drawing tool is active; drag instead of
  clicking to draw a new one. Selecting a text annotation also shows color
  swatches and a font-size control that restyle it in place. Double-click a
  text annotation to edit it; press Delete to remove the selected annotation.
- **Redaction:** drag a rectangle with the redaction tool; choose blur,
  pixelate, or solid black. Redactions cover earlier annotations too.
- **Sketch mode (on by default):** rough hand-drawn strokes, open arrowheads,
  light hachure fills, and a handwritten font for text, using Virgil (the
  Excalidraw handwriting) and Medium roughness out of the box. Toggle the
  scribble button in the annotation bar or in Settings.
- **Roughness levels:** Light (single thin stroke, close to Excalidraw's
  look), Medium (double stroke, default), and Heavy (loose double stroke).
  Pick one in Settings → Style.
- **Handwriting picker:** Virgil (the Excalidraw font, default), Patrick Hand,
  Architects Daughter, Handlee, Caveat, Chalkboard SE, Noteworthy, Marker Felt,
  or the regular system font. Patrick Hand, Virgil, Architects Daughter,
  Handlee, and Caveat are bundled OFL fonts in `Resources/Fonts`; see
  `Resources/Fonts/LICENSES.md`.
- **Return**, **⌘C**, or the checkmark copies the annotated image to the
  clipboard at native Retina resolution. Double-clicking empty space or
  finishing text editing by clicking outside does not copy or close the
  overlay; while editing text, the first **Copy** click finishes the edit.
- **Esc** cancels at any point.
- Region video recording to the save folder, `~/Desktop` by default (H.264
  MP4), with a small stop pill and a link to reveal the file. The recording is
  also put on the clipboard as a file URL.
- **GIF capture:** choose **GIF capture** in the palette (or use **Record as
  GIF…** in the menu bar). Select an area/window, interact while it records,
  then stop with the pill, **Stop Recording**, or the global shortcut.
  Frames are appended to the GIF file as they arrive (no all-frames-in-memory
  buffer). The pill shows elapsed / limit time (for example `0:32 / 0:45`) and
  recording stops automatically at 45 s with the saved-file toast. The
  animated GIF is saved as `Recording <date>.gif` in the save folder, its file
  URL is copied to the clipboard, and a toast links to it. Uses the GIF
  frame-rate setting (10 or 15 fps), honors the video cursor toggle, and scales
  down large regions to a 960 px maximum dimension.
- **Scroll capture:** choose **Scroll capture** in the palette (or use
  **Scrolling Capture…** in the menu bar), select the area/window, then scroll
  the content down or up while the floating pill captures overlapping frames
  and stitches new rows.
  The floating pill appears near the selected area rather than at the top of
  the screen. **Finish** copies the stitched PNG to the clipboard (and shows
  its pixel size); **Cancel** discards it. Vertical scrolling is supported;
  keep the scrolling content inside the selected region and avoid moving the
  selection.
- **Copy text (OCR):** choose **OCR** in the palette and drag an area — it
  OCRs and copies as soon as the selection is made. OCR reads both text and
  QR codes / barcodes (Code 128, EAN, PDF417, Aztec, Data Matrix, etc.) with
  Apple's on-device Vision framework. A toast previews what was copied
  (`Copied 3 lines: “Invoice #42…”`, `Copied code: “https://…”`). Settings →
  **OCR → Keep line breaks when copying text** chooses newline-separated lines
  or space-joined text. OCR mode shows only a compact status pill near the
  selection (`Reading text…`, or `No text found · drag a new area`) with a
  Cancel button; the annotation toolbar is never shown in OCR mode. No
  account, network, or extra permission is needed.
- **Save image (⌘S):** writes the annotated screenshot as a timestamped PNG to
  the same save folder (`~/Desktop` by default).
- Menu-bar only: no Dock icon, no main window.
- Settings for shortcut, copy sound, cursor inclusion, video frame rate, GIF
  frame rate, OCR line-break handling, the save folder for recordings and
  images, and launch at login.

## Reference sheets

- `docs/arrow-symbol-samples.png` — arrows, arrowheads, shapes, widths, and
  pen marks, rendered by the app's own sketch renderer.
  Regenerate with `SimpleShot --style-sheet docs/arrow-symbol-samples.png`.
- `docs/handwriting-samples.png` — handwriting font comparison.

## Self-tests

The app can render checks without touching the screen:

```sh
SimpleShot --selftest-text /tmp/text-test.png     # text rendering
SimpleShot --selftest-export /tmp/export.png      # shapes and annotations
SimpleShot --selftest-sketch /tmp/sketch.png      # sketch style
SimpleShot --style-sheet /tmp/styles.png          # reference sheet
```

Each exits non-zero on failure. The text check covers single-line, multiline,
wrapping, 12–34 pt sizes, bundled handwriting fonts, unknown-font fallback,
empty input, and transparent backgrounds.

## Requirements

- macOS 14 (Sonoma) or later. Tested on macOS 15.
- Xcode 16+ / Swift 6 toolchain.

## Build and run

```sh
./build.sh --open
```

This builds and installs `~/Applications/SimpleShot.app` (or use `./build.sh`
without `--open` to install only, and `--debug` for a debug build). Build
products live in `~/Library/Developer/SimpleShot`, outside the repo. The app
is signed with your Apple Development certificate when available, otherwise
ad-hoc; `build.sh` also generates the app icon on first build.

Unit tests for the pure logic in `SimpleShotKit`:

```sh
swift test --scratch-path ~/Library/Developer/SimpleShot/test-build
```

### First run: Screen Recording permission

macOS requires explicit permission to read the screen:

On first launch SimpleShot asks for Screen Recording itself. That request is
what adds it to the list — macOS does not list apps that never asked.

1. Press the shortcut or choose **Take Screenshot** from the menu-bar icon.
2. If prompted, open **System Settings → Privacy & Security → Screen & System
   Audio Recording** and enable **SimpleShot**.
3. Choose **Quit & Reopen** (or quit and open the app again).

The menu-bar menu also has **Enable Screen Recording…** when access is missing.

> Because the app is ad-hoc signed during development, rebuilding replaces its
> code signature and macOS may ask for Screen Recording access again. Grant it
> once more, or sign with a stable Developer ID certificate for distribution.

## Usage

SimpleShot has no Dock icon or main window. After launching, it lives in the
menu bar (camera icon — on notched Macs it can be hidden by the notch). Press
the shortcut, or open the app again while it is running, to show the command
palette.

1. Press `⌥⇧S` (or your shortcut).
2. Use the command palette:
   - Use ↑/↓ and Return, or click a row.
   - Type letters (or press `/` / click the search field) to filter commands.
   - **Screenshot capture**, **Video capture**, **GIF capture**, **OCR**,
     **Scroll capture**, **Settings**. Esc clears search first, then closes
     the palette.
3. For Screenshot capture, hover a window and click to capture it, or drag
   an area.
   - Drag inside the selection to move it; drag a handle to resize it.
   - A magnifier appears while dragging for pixel-precise edges.
4. Pick a tool, color, and width, then draw inside the selection.
   - The shape button switches between line, rectangle, and circle.
   - The style button cycles solid, dashed, and dotted strokes.
   - The width pill cycles thin/medium/thick.
   - **Text** (`T`): click inside the selection and type. The box starts
     single-line; **Shift+Return** adds a line. Drag the dots at the middle of
     each side to change width/height. Use the toolbar button to change the
     font size. **Return** commits; **Esc** cancels.
   - **Redact** (`B`): choose blur, pixelate, or solid from its menu, then drag
     a rectangle over the sensitive area.
   - **Select** (`V`): drag an annotation to move it. Shapes, text, and
     redaction boxes can be grabbed anywhere inside; arrows/lines/pen strokes
     near the line. A selected arrow/line shows end handles to change its
     length/direction and a center handle to bend it. Drag the body to move it.
     Double-click text to edit it; press **Delete** to remove the selected
     annotation.
5. Press **Return** / **⌘C** / the **Copy** button to copy the screenshot, or
   **Record** to start a video/GIF, or **Capture** in scrolling mode. Press
   **Esc** to cancel.

While waiting for a selection, a small hint follows the cursor:
`Drag to select an area · or click a window · esc`. Over a window it changes to
`Click “Safari” to capture · or drag`. This keeps the instruction right where
you are looking instead of at the top of the screen.

Screenshots are copied as PNG (and TIFF for older apps). Videos are saved to
the save folder as `Recording <date>.mp4` (`~/Desktop` by default) and GIFs as
`Recording <date>.gif`; in both cases the file URL is copied to the clipboard.
**⌘S** instead writes the annotated screenshot to the same folder as
`SimpleShot <date>.png`. Scrolling capture and OCR copy directly to the
clipboard.

### Keyboard shortcuts in the overlay

| Key | Action |
| --- | --- |
| `V` | Select / move |
| `A` | Arrow |
| `L` / `R` / `O` | Line / rectangle / circle |
| `S` | Cycle shapes |
| `P` | Pen |
| `H` | Highlighter |
| `T` | Text |
| `B` | Blur / pixelate / redact |
| `D` | Cycle stroke style (or redaction style when Redact is active) |
| `1`–`7` | Colors |
| `[` / `]` | Thinner / thicker stroke |
| `⌘Z` | Undo |
| `Return` / `⌘C` | Copy |
| `⌘S` | Save image to the save folder |
| `Delete` | Remove the selected annotation |
| `Esc` | Deselect annotation / cancel |
| Arrow keys | Nudge selection (`⇧` for 10 px) |

## Fonts and licenses

The bundled handwriting fonts in `Resources/Fonts` are redistributed
unmodified under the SIL Open Font License 1.1. Copyright notices and the full
license text for each font are in `Resources/Fonts/LICENSES.md`. macOS system
fonts are referenced by name only and are not redistributed.

## Project layout

```
Sources/SimpleShotKit/       Pure logic with no UI (SaveLocation, OCR TextRecognizer,
                             Video/GIF naming, scrolling stitcher, GIF encoder)
Tests/SimpleShotKitTests/    Swift Testing unit tests for SimpleShotKit
Sources/SimpleShot/
  App/                       SimpleShotApp entry point, AppDelegate, SelfTest
  Capture/                   Screen capture service, coordinator, overlay window/view,
                             command palette, scrolling capture, cursor hint
  Annotations/               Annotation model, renderer, image exporter, redaction,
                             text editor/rendering, toolbar, sketch fonts, style sheet
  Recording/                 VideoRecorder (MP4) and GifRecorder (animated GIF)
  Settings/                  Key combo, SettingsStore, SettingsView
  System/                    Carbon global hotkey, Screen Recording permission
  UI/                        Theme/palette, toast and recording pill
  Support/                   Demo desktop image for previews and self-tests
Resources/Info.plist         App bundle metadata (LSUIElement)
Resources/Fonts/             Bundled OFL handwriting fonts and licenses
build.sh                     Build + assemble + sign + install to ~/Applications
tools/make_icon.swift        Programmatic app icon generator
tools/handwriting_samples.swift  Handwriting font comparison renderer
```

## Notes and limitations

- Scrolling capture stitches vertical scrolls (down or up). Horizontal
  scrolling and auto-scrolling the content are not implemented; you scroll the
  window yourself while the pill captures frames.
- GIF recording saves as `Recording <date>.gif`, streams frames to disk, uses
  10/15 fps, shows `elapsed / 0:45` in the pill, auto-stops at 45 s, and scales
  large regions to at most 960 px on the longest side.
- The global capture hotkey remains shown in the palette chip and Settings;
  palette rows are run by click, arrow keys + Return, or search + Return.
- Captures the display under the pointer; multi-display selection across screens
  is not supported yet.
- Video recording has no audio track. Add a microphone/system-audio stream if
  you need it.
- Annotations include arrow, line, rectangle, circle, pen, highlighter, text,
  and blur/pixelate/redact. Text starts single-line; **Shift+Return** adds a
  line. Annotations can be moved with the Select tool, and text can be edited
  by double-clicking it.
- The app needs Screen Recording access; it does not use Accessibility or
  automation permissions.
- If macOS refuses to re-enable an ad-hoc build after repeated rebuilds:

  ```sh
  tccutil reset ScreenCapture app.simpleshot.SimpleShot
  ```

  then launch the app and enable it again.
