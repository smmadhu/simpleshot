# SimpleShot

A deliberately small macOS screenshot and screen-recording tool. No account, no
upgrade banner, no floating widget — just a shortcut, a tiny mode bar, a
selection, and your image on the clipboard.

![SimpleShot overlay](docs/overlay.jpg)

## Features

- **Global shortcut** (default `⌥⇧S`) that can be changed in Settings.
- A compact **Screenshot / Video** bar appears near the pointer.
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
- **Optional sketch mode:** rough hand-drawn strokes, open arrowheads, light
  hachure fills, and a handwritten font for text. Toggle the scribble button
  in the annotation bar or in Settings.
- **Roughness levels:** Light (single thin stroke, close to Excalidraw's
  look), Medium (double stroke), and Heavy (loose double stroke). Pick one in
  Settings → Style.
- **Handwriting picker:** Patrick Hand (default), Virgil (the Excalidraw font),
  Architects Daughter, Handlee, Caveat, Chalkboard SE, Noteworthy, Marker Felt,
  or the regular system font. Patrick Hand, Virgil, Architects Daughter,
  Handlee, and Caveat are bundled OFL fonts in `Resources/Fonts`; see
  `Resources/Fonts/LICENSES.md`.
- **Return**, **⌘C**, the checkmark, or a double-click copies the annotated image
  to the clipboard at native Retina resolution.
- **Esc** cancels at any point.
- Region video recording to the save folder, `~/Desktop` by default (H.264
  MP4), with a small stop pill and a link to reveal the file. The recording is
  also put on the clipboard as a file URL.
- **Save image (⌘S):** writes the annotated screenshot as a timestamped PNG to
  the same save folder (`~/Desktop` by default).
- Menu-bar only: no Dock icon, no main window.
- Settings for shortcut, copy sound, cursor inclusion, video frame rate, the
  save folder for recordings and images, and launch at login.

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
./scripts/build.sh
open build/SimpleShot.app
```

The app is ad-hoc signed so it can run locally. `scripts/build.sh` also
generates the app icon on first build.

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
the shortcut, or open the app again while it is running, to show the
Screenshot / Video bar.

1. Press `⌥⇧S` (or your shortcut).
2. Choose **Screenshot** or **Video**.
3. Hover a window and click to capture it, or drag an area.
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
   **Record** to start a video. Press **Esc** to cancel.

While waiting for a selection, a small hint follows the cursor:
`Drag to select an area · or click a window · esc`. Over a window it changes to
`Click “Safari” to capture · or drag`. This keeps the instruction right where
you are looking instead of at the top of the screen.

Screenshots are copied as PNG (and TIFF for older apps). Videos are saved to
the save folder as `Recording <date>.mp4` (`~/Desktop` by default) and the file
URL is copied to the clipboard. **⌘S** instead writes the annotated screenshot
to the same folder as `SimpleShot <date>.png`.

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
Sources/SimpleShot/
  main.swift                 App entry point
  AppDelegate.swift          Menu-bar item, menu, settings window
  Settings.swift             Key combo model, palette, persisted settings
  HotKeyManager.swift        Carbon global hotkey
  ScreenPermission.swift     Screen Recording permission flow
  CaptureService.swift       ScreenCaptureKit screenshot capture
  CaptureCoordinator.swift   Wires hotkey → mode bar → overlay → clipboard/video
  ModeBar.swift              Screenshot / Video popover
  OverlayController.swift    Full-screen frozen capture window
  OverlayView.swift          Selection, handles, annotations, keyboard handling
  Annotation.swift           Annotation model, renderer, image export
  Redaction.swift            Core Image blur/pixelate redaction renderer
  TextEditorBox.swift        Transparent text box with resize handle
  TextImageRenderer.swift    Rotatable text rendering
  ToolbarView.swift          SwiftUI annotation toolbar
  Toast.swift                "Copied" toast and recording pill
  VideoRecorder.swift        SCStream + AVAssetWriter region recording
  SettingsView.swift         SwiftUI settings + shortcut recorder
  Demo.swift                 Synthetic desktop for previews/self-tests
Resources/Info.plist         App bundle metadata (LSUIElement)
scripts/build.sh             Build + assemble + ad-hoc sign the .app
scripts/make_icon.swift      Programmatic app icon generator
```

## Notes and limitations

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
