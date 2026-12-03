# CarDash

iPhone dashboard for a car's OBD2 data, read live from a Bluetooth LE ELM327 dongle.
Pure Swift: SwiftUI with Liquid Glass, iOS 27+.

Built and tested on a **Toyota Yaris III Hybrid** (2013). Standard OBD2 values work on most
petrol cars; the hybrid data (HV battery, motor-generators) uses Toyota's own diagnostic
requests and should also work on other Toyota hybrids of that generation (not tested).

CarDash is not affiliated with Toyota.

## Features

- **Live dashboard**: speed, rpm, hybrid battery power and charge, EV / petrol mode, fuel
  consumption, temperatures, fuel level. Turn the phone sideways for a full-screen cockpit.
- **Trip history**, recorded automatically while connected: distance, L/100 km, share of
  electric driving, energy recovered, charts for speed, battery and fuel flow.
- **Route map** of each trip from the phone's GPS, green where the car drove on electricity
  and orange with the petrol engine.
- **Raw data view** with every PID and its raw answer, to check formulas.
- **Demo mode** with a simulated drive, for trying the app without a car.

What was measured on the car (ECUs, formulas, polling speed) is in [docs/OBD2.md](docs/OBD2.md).

## Code

| Folder | What |
|---|---|
| `CarDash/OBD/` | CoreBluetooth link, ELM327 driver (actor), response parsing, PIDs, polling loop |
| `CarDash/Trips/` | Trip maths, SwiftData model, recorder, route split by driving mode |
| `CarDash/Location/` | Phone GPS during live sessions, for the route map |
| `CarDash/App/` | App entry point, `AppModel` (connection, live values, demo) |
| `CarDash/UI/` | Dashboard (portrait + landscape cockpit), trips + Swift Charts + map, settings |
| `CarDashTests/` | Swift Testing: parsing, formulas on real car frames, polling, trip maths, route |

## Build

Requirements: Xcode 27+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen
open CarDash.xcodeproj
```

Pick your team in *Signing & Capabilities* to run it on an iPhone. Tests: `⌘U` in Xcode.

The simulator has no Bluetooth. Launch arguments (Edit Scheme › Run › Arguments):

| Argument | Effect |
|---|---|
| `-demo` | simulated drive |
| `-fakeTrips` | replaces the history with 14 generated trips |
| `-tab trips` / `-tab settings` | opens that tab |
| `-openTrip YES` | opens the latest trip |
