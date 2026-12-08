# Rush

A top-down racing game made with Godot 4: every corner counts. Time trials on 15 tracks, a new daily track every
day, endless random tracks, a police chase through the city, a night track lit only by headlights, fun tracks with
oil, mud, boost pads and ramps, four cars with different handling, and ghosts of your own best laps.

**Download** for Windows and Linux: [latest release](https://github.com/toczler/rush/releases/latest).
The game runs fully offline; there is no browser version and no online mode in this release.

German and English (switch in the main menu). Source code comments are in English; the identifiers are German.

![Main menu](docs/haupt.png)

| | |
|---|---|
| ![City track](docs/rennen.png) | ![Night track](docs/nacht.png) |
| ![Police chase](docs/jagd.png) | ![Track selection](docs/strecken.png) |
| ![Garage](docs/garage.png) | ![Controls](docs/hilfe.png) |

## Modes

| Mode | What it is |
|---|---|
| Rennen fahren (race) | Time trial on 15 fixed tracks: road circuits, rally tracks with gravel, fun tracks with obstacles, a night track and a city course |
| Tagesstrecke (daily track) | One of 60 generated tracks, a different one every day (UTC) |
| Freies Fahren (free driving) | Random tracks; N for a new one, L to keep it |
| Verfolgungsjagd (police chase) | On the city course: three police cars chase you; survive two laps without being stopped |

## Cars

| Car | Character |
|---|---|
| Blitz | The original: balanced and direct |
| Kiesel | Rally car: hardly slower on grass, a bit sluggish on asphalt |
| Pfeil | Highest top speed, slides more in corners |
| Brocken | Sticks in every corner, slower to accelerate |

All four cars are available from the start. Your best times, ghosts, car choice and paint are saved locally
(Windows: `%APPDATA%\Godot\app_userdata\Rush\rush.json`).

## Controls

| Key | Action |
|---|---|
| W / ↑ | Throttle |
| S / ↓ | Brake / reverse |
| A D / ← → | Steer |
| Space | Handbrake (drift) |
| Enter | Back to the last checkpoint (the clock keeps running) |
| R | Restart |
| G | Ghosts on/off |
| T / M | Effect sounds / engine sound on/off |
| Esc / P | Pause |
| F / F11 | Fullscreen |
| N / L | Free driving: new track / keep track |

Gamepad: RT/A throttle · LT/B brake · stick/d-pad steer · X/RB drift · Y respawn · Start pause.

## How it works

- **Physics** (`godot/skripte/physik.gd`): fixed step of 1/120 s, no randomness, a plain class without the scene
  tree. It is a port of the JavaScript physics in `referenz/physik.js`; `physik_test.gd` compares both.
- **Tracks** (`strecke.gd`, `godot/daten/strecken/*.json`): centre lines with surfaces and obstacles, pre-built as
  JSON. Random and daily tracks are generated from seeds (port of `referenz/strecken.js`).
- **Drawing**: the track is built once as static meshes (`strecken_bild.gd`), the moving world on top (`welt.gd`),
  night tracks as a shader (`nacht.gd`). Sound is synthesised at runtime (`klang.gd`).
- **Server code** (`api.gd`, `online.gd`): the game was written against a leaderboard and online-race server. No
  server is included or configured, the menus hide everything that needs one, and this release is offline only.

## Run, test, export

Needs [Godot 4.7](https://godotengine.org/) (standard build, no .NET) and, for the tools, Node.js.

```sh
godot --path godot                                                        # play
node werkzeuge/golden_export.js                                           # comparison data from the JS physics
godot --headless --path godot --script res://skripte/physik_test.gd       # Godot vs. JS: 0 errors expected
node werkzeuge/bot_zeiten.js                                              # bot lap times of all cars on all tracks (balancing)
godot --path godot -- --testordner=x --rennen=monako --bot --screenshot=shot.png --nach=10   # screenshot self test
```

The physics test runs 126 drives and 27,000 single steps; geometry and single steps agree to about 1e-12 and the
first two lap times are identical. Over long drives, last-bit differences of sin/cos/exp between Godot and V8 make
paths drift apart, which the test allows from lap 3 on.

Exports need the Godot export templates; set `$env:GODOT` if `godot` is not on your PATH:

```powershell
./export_windows.ps1   # export/windows/Rush.exe
./export_linux.ps1     # export/linux/rush.x86_64
```

## Files

| Path | What it is |
|---|---|
| `godot/` | The Godot project (`skripte/` scripts, `daten/` tracks and texts) |
| `referenz/` | JavaScript reference: physics and track geometry |
| `werkzeuge/` | `golden_export.js` (test data), `bot_zeiten.js` (balancing) |
| `docs/` | Screenshots |

## Licence

MIT, see [LICENSE](LICENSE). Some track layouts follow the shape of real circuits; the names are altered and no
logos or other branding are used.
