# Sunrunner: Chase the Dusk

A one-thumb endless flyer for Android, made with Godot 4.5 (Compatibility renderer).
Haven's Heartlight has cracked; you fly west after the setting sun, catching sun shards
to keep the light alive, across the five worlds of Veyra.

Everything is built in code: crafts (`scripts/ships.gd`), worlds (`scripts/world.gd`),
sky (`scripts/sky.gdshader`), sounds and music (`tools/make_audio.py`). No model or
licensed audio files, which keeps the first download small (target: under 70 MB).

## Layout
- `godot/scripts/run.gd`: the flight (lane objects, weapons, sun meter, Dawn Gates)
- `godot/scripts/main.gd`: screens (story, menu, hangar, worlds, HUD, continue, score)
- `godot/scripts/rules.gd`: game numbers (prices, upgrade costs, world unlocks)
- `godot/scripts/ads.gd`: AdMob through the NeonAds plugin (`android-ads-plugin/`); test units until the store build
- `godot/tests/sim.gd`: rule checks run by CI; `tests/*_shot.tscn`: screenshot scenes

## Ads rules
Rewarded only for: continue (sun +15 s), double shards, test-fly a ship, daily free upgrade.
Full-screen ad only between runs, at most 1 in 3 runs and never in the first runs.
Banner only on menus and the hangar. "Remove ads" purchase comes with the store build.

## Build
CI (`.github/workflows/godot.yml`) builds the APK on every push and publishes it on the
default branch at `releases/download/test-build/sunrunner.apk`.
