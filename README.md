# Runaround

A small iPhone app for door-to-door sales on foot. You run a loop, walk into each business on it, tick it off with how it went, and post the run to Strava.

Built for running between allied-health clinics for [Routiq](https://routiq.ai), but the list can be any set of doors.

## What it does

- **Runs:** a list of loops, each with numbered stops on a map.
- **Record:** tracks the run with the phone's GPS, including with the screen off.
- **Tick off:** at each door, one tap for how it went (met the owner, left a card, come back, not interested, closed) plus a note.
- **Strava:** record the run on your watch as usual. When you finish, the app finds that run on your Strava and writes the doors onto it. With no watch, it can post the phone's own recording instead.
- **Directions:** opens Google Maps (or Apple Maps) with walking directions to a door, or through your next nine doors in order.
- **Door log:** share the list of visits as text.

Everything stays on the phone. There is no server.

## Run it

You need a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
```

```bash
open ClinicRuns.xcodeproj
```

To put it on your own phone, create `Local.xcconfig` next to `project.yml` with your Apple team:

```
DEVELOPMENT_TEAM = ABCDE12345
```

## Your own doors

The repo ships with made-up sample runs in `ClinicRuns/runs.sample.json`. To use your own, add `ClinicRuns/runs.local.json` in the same shape. That file is ignored by git so your list stays private.

Each stop needs a name, an address and a latitude and longitude. `n` is its number on the run; leave it `null` for an extra that is nearby but not on the route.

## Strava

1. On strava.com open Settings, then My API Application, and create an app.
2. Set Authorization Callback Domain to `localhost`.
3. In the app, tap the gear and paste your Client ID and Client Secret.

The keys are kept in the phone's keychain. Set a privacy zone around your home in Strava so the start of each run is hidden.

## Fonts

The look uses the Scanline typeface for headlines and numbers. The font files are not in this repo. Put `Scanline-Black.ttf` and `Scanline-Medium.ttf` in `ClinicRuns/Fonts/` if you have them. Without them the app uses the system font.

## Licence

MIT. See [LICENSE](LICENSE).
