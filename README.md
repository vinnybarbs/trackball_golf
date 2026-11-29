# Trackball Golf (working title)

An original arcade golf game built around the trackball swing, made to run as a
port on a Batocera cabinet. Target hardware: Beelink SER3 (Ryzen 3 3200U,
Vega 3 graphics). Built with [Godot 4.3](https://godotengine.org/).

![Prototype screenshot](docs/screenshot.png)

This is the **swing prototype**: one par 4, full ball physics, trackball swing,
putting, wind, shot tracer. The point of this stage is to judge how the swing
feels on the real cabinet.

## How to play

| Control | Trackball / cabinet | Keyboard | Gamepad |
| --- | --- | --- | --- |
| Swing | Roll the ball toward you, then roll it forward. Faster forward roll = more power. | Hold Space, release to hit | Hold A |
| Hook / slice | Roll forward at an angle: angled right fades or slices, angled left draws or hooks | | |
| Spin in flight | Roll during the first second of flight: sideways curves, back adds backspin | | |
| Aim | Small sideways rolls before swinging, or the arrow buttons | Left / Right, A / D | D-pad left / right |
| Change club | Button 2 (next), Down (previous) | Alt or E / Q | Shoulder buttons, D-pad up / down |
| Hole overview | Player 2 start | V | Y |
| Continue / replay | Start | Enter or 1 | Start |
| Quit to Batocera | Hotkey + Start | Esc | Hotkey + Start |

Going past 100% power (the white line on the meter) adds distance but
exaggerates any hook or slice.

## Tuning the trackball

Every trackball and encoder reports a different number of counts, so the
power scale is adjustable. With a keyboard plugged in:

- **F1** shows a debug panel with the last swing's speed in counts per second.
- **F2** makes full power harder to reach, **F3** easier (5% per press).
- **F4** flips the trackball's forward/back direction if the swing feels reversed.
- **F5** switches to low quality (no shadows or grass tufts, 75% render scale) if the frame rate drops. F1 shows FPS.

Settings save automatically to `/userdata/saves/ports/TrackballGolf/`.

## Install on Batocera

1. Download the `TrackballGolf-batocera` build from the latest run on the
   [Actions tab](../../actions) (or export it yourself, below).
2. Copy its contents into `/userdata/roms/ports/` on the cabinet (over the
   network share `\\BATOCERA\share\roms\ports` or by SSH). You should end up with:
   ```
   roms/ports/TrackballGolf.sh
   roms/ports/TrackballGolf.sh.keys
   roms/ports/TrackballGolf/TrackballGolf.x86_64
   ```
3. In Batocera: Main menu > Game settings > Update gamelists. Trackball Golf
   appears under Ports.

If it doesn't start, SSH in and run `chmod +x /userdata/roms/ports/TrackballGolf.sh`.

## Develop

- Open the folder in Godot 4.3 and press Play. A mouse works as a trackball.
- Physics checks: `godot --headless --path . -s tests/test_physics.gd`
- Play-through with screenshots (needs a display or `xvfb-run`):
  `godot --path . --fixed-fps 60 -s tests/smoke_test.gd -- /tmp/shots`
- Review stills: `godot --path . --fixed-fps 60 -s tests/stills.gd -- /tmp/stills`
- Export: Project > Export > Linux (or `godot --headless --export-release "Linux" build/linux/TrackballGolf.x86_64`).

### Layout

| Path | What it is |
| --- | --- |
| `scripts/ball_sim.gd` | Ball flight (drag, spin lift, wind) and roll (slopes, surfaces, cup) |
| `scripts/course.gd` | The hole: height function, surfaces, terrain and tree meshes |
| `scripts/swing.gd` | Trackball motion to swing power and angle |
| `scripts/clubs.gd` | Club set and launch conditions |
| `scripts/main.gd` | Game loop, camera, aiming, scoring |
| `scripts/hud.gd` | On-screen display |
| `scripts/scenery.gd` | Procedural trees, shrubs, grass tufts, distant hills |
| `shaders/` | Turf, foliage, water and sky shaders |
| `batocera/` | Port launcher, hotkey exit mapping, gamelist entry |

### Performance budget (SER3)

Compatibility renderer, 720p internal resolution scaled to the screen,
procedural shaders instead of textures, every kind of foliage drawn as one
instanced mesh (about 15 draw calls for the whole scene), the terrain
excluded from the shadow pass, and one shadowed light. F5 drops to a low
preset if needed. Keep new art inside that budget so it holds 60 fps.
