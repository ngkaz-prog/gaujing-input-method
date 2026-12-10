# STATUS — Gaujing standalone input method (foundation)

Date: 10 Dec 2026. Built on a Linux VM (no macOS toolchain), so **nothing
here has been compiled**. The first GitHub Actions run is the real
compile test. This file is the handover for the next session: what is
done, what is stubbed, and what to verify on a Mac.

## What is implemented (in this foundation)

- **Xcode project** (`Gaujing.xcodeproj/project.pbxproj`, hand-written —
  xcodegen is not available on Linux): one macOS app target `Gaujing`,
  macOS 13.0+, Swift 5.0, ad-hoc signing (`CODE_SIGNING_ALLOWED=NO`,
  `CODE_SIGN_IDENTITY=""`), Debug + Release configs, shared scheme.
  Structure validated mechanically (balanced braces, every referenced
  UUID defined, every listed source file exists on disk, build-phase
  wiring counts check out). Not yet opened in Xcode.
- **App entry** (`Gaujing/AppDelegate.swift`): `@main` AppDelegate,
  creates `IMKServer(name: "Gaujing_Connection", bundleIdentifier:
  "ai.muse.gaujing")`. Bundle id + connection name match Info.plist.
- **Input controller** (`Gaujing/GaujingInputController.swift`):
  full key routing (see README keyboard table), composing code (0–3
  digits), candidate lookup, marked text (preedit), commit/cancel,
  Backspace, Esc, Space/Return = first candidate, Left/Right + numpad 0
  paging, 關聯字 trigger (numpad `.` + backtick), 標點 trigger (0 on
  empty input), top-row digits commit as plain numbers, Shift+top-row
  digit passes through as a symbol, Cmd/Ctrl/Option shortcuts pass
  through. Learned-selection recording on code picks.
- **Code table loader** (`Gaujing/CodeTable.swift`): loads bundled
  `CodeTable.json` (`[String: [Candidate]]`, weight order) and
  `Associate.json` (`[String: [String]]`) via JSONDecoder. Logs loudly
  if a file is missing/invalid.
- **Candidate window** (`Gaujing/CandidateWindow.swift`): borderless
  non-activating floating NSPanel, 3×3 grid in **numpad order**
  (7 8 9 top, 4 5 6 middle, 1 2 3 bottom; list index i sits at numpad
  position i+1), number label per cell, detail label (punctuation name
  / 關聯字 word), header with title + page `n/m`, mouse click picks a
  cell, positions below the caret line (above it if no room), clamps
  into the visible screen frame, falls back to the mouse location.
- **Learned user dictionary** (`Gaujing/UserDictionary.swift`):
  `code -> char -> count`, JSON in
  `~/Library/Application Support/ai.muse.gaujing/userdict.json`
  (atomic writes). Ordering: learned count desc, then dict weight desc.
- **Punctuation** (`Gaujing/Punctuation.swift`): all 23 marks + names,
  verbatim from the Rime `punct_translator.lua` (same order).
- **Converter** (`tools/convert_dict.py`): reads the canonical Rime
  dict + associate Lua (falls back to `vendor/` snapshots), writes
  compact JSON, validates (24,246 entries, 680 codes, 0 malformed;
  5,712 associate entries, 0 unparsed) and runs sanity checks on
  live-verified codes (313 醫, 950 香, 491 港, 444 說, 670 嘅,
  470 為, 839 數 first; 言/高 in 440; 成 in 220+740; 乜 in 975;
  醫→生). Vendored snapshots produce byte-identical JSON.
- **Generated data** (`Gaujing/Resources/`): `CodeTable.json`
  (647 KB, 680 codes, 24,246 chars, max 1,162 candidates in one code)
  and `Associate.json` (236 KB, 5,712 first-chars), both committed.
- **GitHub Actions** (`.github/workflows/build.yml`): `macos-14`,
  checkout → converter sanity run → `xcodebuild -scheme Gaujing
  -configuration Release` (ad-hoc) → verify bundle + plist keys →
  upload `Gaujing.app` artifact.
- **Docs**: this file, `README.md` (build/install/usage), `vendor/README.md`
  (snapshot sync rule).

## What is stubbed / TODO (next session)

1. **Compile it.** First GitHub Actions run (or local `xcodebuild` on
   a Mac) is the real test. Expect small fixes: Swift API details
   (IMK method signatures), the pbxproj (Xcode may want a tweak), the
   scheme. Fix from the build log; do not guess further on Linux.
2. **Verify IMKServer finds the controller.** The code relies on the
   documented behaviour that `IMKServer` instantiates the app's
   `IMKInputController` subclass automatically. If the controller is
   never created on macOS (no input happens), the server needs an
   explicit hook — research the current IMK sample / delegate pattern
   and adjust `AppDelegate.swift`.
3. **Verify caret positioning.** `caretScreenRect` uses
   `firstRect(forCharacterRange:actualRange:)` with an
   `attributes(forCharacterIndex:lineHeightRectangle:)` fallback.
   `firstRect` is documented to return screen coordinates, but if the
   grid lands in the wrong place on a real Mac, convert the line rect
   through the client's window instead (see the TODO comment in
   `GaujingInputController.swift`).
4. **Verify the keycode split on her keyboard.** The numpad/top-row
   keycodes in `GaujingInputController.Key` are the standard macOS
   virtual keycodes. Test on Kazper's office keyboard (full-size,
   numpad) AND her MacBook (no numpad): numpad digits build codes,
   top-row digits type numbers, backtick opens 關聯字, top-row 0 opens
   標點. Note: this split is the behaviour she originally asked for
   (v0.7) but Squirrel could not do — confirm she still wants it in
   the standalone app (the Squirrel version, v0.8+, treats both rows
   the same).
5. **Test the full flow on her Mac:** install per README, type
   313 → 醫, 440 → 高, 950 → 香, 491 → 港; 220/740 → 成; 670 → 嘅;
   470 → 為 first; 975 → 乜 second; grid click picks; paging
   (Left/Right, numpad 0) across a big group (e.g. a 100+ candidate
   code); 關聯字 after 醫 (numpad `.` and backtick); 標點 via 0;
   learned order (pick a 2nd candidate, retype the code, check it is
   first); Esc/Backspace; typing numbers with the top row while in
   Chinese mode.
6. **App icon.** None yet (no `AppIcon` asset catalog). Add one before
   sharing the app with anyone — a simple 「九」 glyph is the obvious
   choice. Also consider a menu-bar / input-menu icon if wanted.
7. **No phrases.** Single characters only, like the Rime version.
   Phrases would need a phrase table + a different candidate model.
   Out of scope for the foundation; decide later with Kazper.
8. **No letter-key mode.** Numpad is the main mode (her choice).
   The Rime letter-key schema exists (`gaujing_letter.schema.yaml`)
   if a laptop mode is ever wanted here — it would be a key-map layer
   (U=4, I=5, O=6, J=1, K=2, L=3, M=0), unconfirmed mapping.
9. **README's install step (log out/in)** is the standard path; test
   whether `killall` + relaunch or just adding the input source is
   enough on her macOS version, and tighten the README if so.
10. **Keep `vendor/` in sync.** Whenever the canonical dictionary
    (`../files/jiuxing.dict.yaml`) or associate data changes, re-copy
    into `vendor/` and re-run the converter (see `vendor/README.md`).
    The converter prints which source it used — check it in CI logs.

## Blockers / things I could not verify here

- **No macOS toolchain on this VM** (no Xcode, no `xcodebuild`, no
  Swift compiler): Swift syntax, AppKit/IMK API usage, the pbxproj
  and the scheme are all written from the documented APIs and
  validated only mechanically (see above). Compilation is the first
  real gate.
- **No access to her Mac in this session** (by design — no deploy,
  no repo created). All install/test steps are for the next session
  with Kazper.
- **IMK runtime behaviour** (controller instantiation, caret rect
  coordinates, marked-text rendering in different apps) can only be
  confirmed on a real Mac — items 2–5 above.
