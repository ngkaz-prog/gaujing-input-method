# 九形 — standalone Q9-style input method for macOS

A native macOS input method (Input Method Kit) that types Chinese the
Q9 **字形** way: type a 3-digit code on the numpad, pick the character
from a **3×3 grid**. Free, for personal use.

> **Not Q9.** Q9 / 九方 is a commercial product — its brand, logo and
> dictionary are proprietary. This app is a rebuild from Q9's *published
> decomposition rules* (the 2001 course material + official website
> tables) under the neutral name 「九形」. It does not copy Q9's
> dictionary file, does not use Q9 branding, and is not for sale or
> public distribution. Personal use only.

## Why a standalone app (and not just Squirrel)?

Kazper already has a working Rime/Squirrel version (see the parent goal
folder). The standalone app exists for the two things Squirrel cannot do:

1. **A real 3×3 candidate grid.** Squirrel only offers a vertical list
or one horizontal row. Q9's grid maps candidates to numpad positions
(7 8 9 on top, 4 5 6 in the middle, 1 2 3 at the bottom), so picking
is spatial and fast — no reading down a list.
2. **A clean numpad / top-row split.** A native app sees raw key events
and can tell numpad keys (`kVK_ANSI_Keypad1…9`) from top-row keys
(`kVK_ANSI_1…0`). So the numpad is the Chinese channel and the top
row stays plain numbers — the 中英唔使切換 advantage. Squirrel/Rime
treats both rows as the same key, so the Squirrel version cannot
split them (its top row also types codes).

## How a code works

Feature digits (numpad layout):

| 橫 7 | 豎 8 | 撇 9 |
| 點 4 | 折 5 | 圓 6 |
| 十 1 | 交 2 | 缺 3 |

- 獨體字: `<feature><component>0` — e.g. 音 410, 字 450
- 分體字: `<left feature><component><right feature>` — e.g. 韻 416
- Max 3 digits, then pick. Candidates appear only for a complete code.

Verified codes (same table as the Rime version): 醫 313, 覽 319,
音 410, 韻 416, 香 950, 港 491, 言/高 440, 說 444, 成 220 and 740,
嘅 670, 為 470, 乜 975, 數 839. The table holds 24,246 Traditional
characters (single characters only, no phrases), ordered by
Cantonese-first frequency.

## Keyboard

| Key | What it does |
| --- | --- |
| Numpad 1–9 | Build the 3-digit code; once the grid is open, pick that grid position |
| Numpad 0 | Next page when a menu is open; with empty input, open the 標點 picker; while typing a code it is the 3rd digit |
| Numpad `.` | 關聯字 (related characters) after a character is committed |
| Backtick `` ` `` | 關聯字 too (for MacBooks with no numpad) |
| Numpad Enter | Commit the first candidate (like Return) |
| Top row 0–9 | **Always plain numbers** — commit the digit itself; never a code, never a selection |
| Top row 0 (empty input) | Also opens the 標點 picker (same as numpad 0) |
| Space / Return | Commit the first candidate on the current page |
| Esc | Cancel the composing code / menu |
| Backspace | Delete one code digit |
| Left / Right | Previous / next candidate page |
| Letters, etc. | Pass through untouched (English stays English); an open menu is cancelled first |
| Shift + top-row digit | Symbol (e.g. Shift+3 = #) — passes through |

**標點 picker** (press 0 with empty input): 23 full-width marks,
most-used first — 。 ， 、 ？ ！ ； ： 「 」 『 』 （ ） 《 》
… — ～ · 〈 〉 — each labelled with its name. Pick 1–9, Space for
the first, Esc to dismiss, 0 / Left / Right to page (3 pages).

**關聯字** (numpad `.` or `` ` `` after a character): up to 9 characters
that most often follow it, each labelled with the two-character word
(e.g. 醫 → 療 醫療, 院 醫院, 生 醫生…). Pick 1–9, Space for the
first, Esc to dismiss.

**Learned order:** when you pick a candidate, the app remembers it
(`~/Library/Application Support/ai.muse.gaujing/userdict.json`) and that
character rises to first for that code next time. Dictionary order is
the baseline; learning only promotes. To reset all learned order,
delete that file while the input method is not running.

## Build

### GitHub Actions (recommended — no Mac/Xcode needed locally)

Push to `main` (or open a PR, or run manually). The workflow
(`.github/workflows/build.yml`) runs on `macos-14`, regenerates the
code tables, builds Release with ad-hoc signing, and uploads
**Gaujing.app** as an artifact. Download it from the run's Artifacts.

### Local (on a Mac with Xcode)

```sh
git clone <repo>
cd standalone
# Optional: regenerate the bundled tables from the dictionary
# (also runs automatically as an Xcode build phase).
python3 tools/convert_dict.py
xcodebuild -project Gaujing.xcodeproj -scheme Gaujing \
-configuration Release CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" build
# The app is at build/Build/Products/Release/Gaujing.app
# (or use -derivedDataPath to choose the location).
```

Requires macOS 13.0+ to run; Xcode 15+ to build. The project is a
hand-written `project.pbxproj` (no xcodegen) — open it in Xcode to
verify, and see `STATUS.md` for what could not be verified on Linux.

## Install

1. Copy `Gaujing.app` to `/Library/Input Methods/` (needs admin;
`~/Library/Input Methods/` also works for the current user only).
2. Log out and back in (or restart) so the system sees it.
3. System Settings → Keyboard → Input Sources → `+` → find **九形**
and add it.
4. Switch to it from the menu-bar input menu. Type a code on the
numpad, e.g. `313`, and pick from the 3×3 grid.
5. **First launch:** macOS will block it (ad-hoc signed, not notarised).
Right-click `Gaujing.app` → Open → Open, once. After that it runs
normally. Do not delete the app while it is the active input method.

To uninstall: switch to another input method first, then remove the
app from `/Library/Input Methods/` and log out/in.

## Project layout

```
standalone/
Gaujing.xcodeproj/ Xcode project (hand-written project.pbxproj)
xcshareddata/xcschemes/ Gaujing scheme
Gaujing/
AppDelegate.swift @main — creates the IMKServer
GaujingInputController.swift key routing, menus, marked text, learning
CodeTable.swift code table + 關聯字 loaders (bundled JSON)
CandidateWindow.swift the 3x3 grid panel (numpad-ordered)
UserDictionary.swift learned selections (JSON, Application Support)
Punctuation.swift the 23 標點 marks + names
Info.plist bundle id ai.muse.gaujing, LSUIElement, IMK name
Resources/
CodeTable.json generated: 680 codes, 24,246 chars
Associate.json generated: 5,712 first-chars
tools/
convert_dict.py dict + associate converter (with sanity checks)
vendor/
gaujing.dict.yaml snapshot of the canonical Rime dictionary
associate_data.lua snapshot of the canonical 關聯字 data
.github/workflows/build.yml macOS build + artifact upload
```

## Data — where the codes come from

The single source of truth is the Rime dictionary in the parent goal
folder (`../files/jiuxing.dict.yaml`), rebuilt from the Q9 字形
decomposition rules + the verified 81-cell component table (2001 PPT,
corrected by the official Q9 website). `tools/convert_dict.py`
converts it to the compact bundled JSON at build time (Xcode build
phase, and the GitHub workflow). The repo also carries `vendor/`
snapshots of the dictionary + 關聯字 data so the GitHub build is
self-contained (the runner has no `../files/`). **If the canonical
dictionary changes, re-copy it into `vendor/` and re-run the converter**
(see `vendor/README.md`). Never regenerate the dictionary from
`gen_q9.py` — that would lose manual fixes (成 dual code 220/740,
嘅 boost, 為/爲 order, Cantonese re-weighting).

## Known limitations (first skeleton)

See `STATUS.md` for the full list. Headlines: the project has **not
been compiled** (no macOS toolchain on this Linux VM) — the first
GitHub Actions run is the real compile test; caret positioning and
the IMKServer controller-instantiation path are written from the
documented API but **not yet verified on a Mac**; no app icon yet;
no phrases (single characters only, like the Rime version); no
letter-key mode (numpad is the main mode, as Kazper chose).
