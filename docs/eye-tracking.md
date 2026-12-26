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

## Calibrate eyes (in the app)

Settings → Tracking → **Calibrate eyes** (or the app menu). Thirteen dots, about half a minute, head
still: nine are fitted (`gaze_calibration`), four others only judge the fit. A mean error of up to
4° there is kept (twelve numbers in UserDefaults); then a ring follows the eyes, to check by
looking around. Esc ends it. Where someone looked is not kept. Pure part: `EyeCalibration.swift`,
`tools/test-eye-calibration.sh`. First worn 2026-12-23: 1.0° at the check dots.

## Eye distance (IPD)

Settings → Tracking → "Measure" shows the distance between the two eye origins the gaze stream
reports (median of the last 2 s) beside the headset's IPD dial, and says what to turn the dial to
(`IPDMeasure.swift`, `tools/test-ipd-measure.sh`, `Gaze::ipd_mm`). The app changes nothing by
itself: it already uses the dial's value. **A trial: not tried on the headset, and not checked
against a ruler.** The log line is `[eyes] distance … mm, dial … mm`.

## Side comfort

It is on, at a blink, until something else is chosen (`SideComfort.onByDefault`); a choice once made is kept. The eyes button goes through off, "at a blink", "soft edges" and "switching". "At a blink" changes
only while the eyes are closed: look aside and nothing happens, blink and it changes; the same
back. So the wearer chooses the moment. Soft edges (what the Settings
switch turns on unless "switching" was chosen) needs no eye tracking: the video is 3D up to 45
degrees to either side of its middle and flat from 65, in between a ramp. Nothing changes with
time. In the ramp a near thing may show a faint second outline. What follows is "switching".

A switch (Settings → Tracking, or the eyes button in the video's View drawer). While
a 3D video around the viewer plays: eyes more than 22° to a side, or the look more than 38° from
the video's straight ahead, and the right eye changes to the left eye's picture in 0.05 s (worn first with 0.3 s: the fade was seen); 3D returns
within 16° and 30°. A reading under 0.03 s is noise. Without a calibration the head alone is
used. `SideComfort.swift`, `tools/test-side-comfort.sh`. **The angles are a first guess, not tried
on the headset yet.**
