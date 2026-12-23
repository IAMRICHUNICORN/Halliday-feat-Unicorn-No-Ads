# Eye tracking

Status: the headset's gaze stream is read by `halliday-probe gaze` only; the app does not use it
yet. The calibration fit is in `core/halliday-core/src/psvr2/gaze_calibration.rs`, not wired in.

## Probe

Close Halliday, connect the headset, then (the pause is for putting the headset on):

```sh
cd core && cargo build --release -p halliday-probe && sleep 20 &&
  cargo run --release -p halliday-probe -- gaze --guide -s 48 -r ../recordings/gaze.csv
```

`--guide` speaks where to look (center, left, right, up, down, eyes closed; 4 s each, twice);
move only your eyes. Gaze data are personal: `recordings/` is git-ignored, keep them there.

## What one PS VR2 sent (2026-12-23)

Valid gaze directions with no user calibration loaded (`calibration_id` 0), in about 96 % of
open-eye samples. +x is the wearer's left, +y up, +z forward. A steady look varies by about
0.3 to 0.6 degrees. "Center" read about 11 degrees up: absolute accuracy needs a calibration.
