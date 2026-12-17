# sparky-stereo-spaceweather

Space weather for the edition's weather icons (queue row 857).
Daniel, 2026-11-24, on the Sparky Stereo Real Weather look: "we could find a way to connect to the space weather, if possible - that would make the real sun more real"; "consider adding aurora borealis to north cities, specially if we can connect to space weather".

- `sparky-stereo-spaceweather.timer` (user) starts `sparky-stereo-spaceweather.service` one minute after the login and every five minutes after it; the program decides whether a download is due and exits at once when it is not.
- Space weather is on for the Sparky Stereo Real Weather look and off for the others until the person sets the switch on the Weather Icons page (`sparky-stereo-weatherrc`, group `SpaceWeather`: `Enabled`, `Level` 10, 50 or 90, `Metered`, `Refresh` Hourly, Quarter or Manual).
- It asks `services.swpc.noaa.gov` for two files that are the same for everyone, with `If-None-Match` and `If-Modified-Since`, the client name `sparky-stereo-spaceweather/VERSION`, no cookie and no place: `/json/ovation_aurora_latest.json` and `/json/goes/primary/xray-flares-latest.json`.
- The cache, in `~/.cache/sparky-stereo-spaceweather`: `aurora.grid` (`SWG1`, the observation and forecast times as two little-endian 64-bit seconds, then 65,160 bytes, latitude rows from -90, longitudes from 0 east) and `state.json` (validators, times, the last attempt and its reason, the next one).
- On a metered connection (NetworkManager's `Metered` 1 or 3) it downloads nothing, says so once per account (`~/.local/state/sparky-stereo-spaceweather/notices`) and starts again by itself at the first tick on another connection.
- When NetworkManager does not answer on the system bus, a metered connection cannot be seen: the downloads are not held, the service's log says so and the Weather Icons page says it in words.
- A failure keeps the last data and its reason; the retry spacing doubles from five minutes up to the chosen refresh; two requests are never less than a minute apart.
- `org.sparky.spaceweather`: `SpaceWeather { latitude; longitude; conditionIcon }` gives `aurora`, `iconName`, `value` and `toolTip`; `SpaceWeatherStatus` gives the page's `text`, `reason`, `enabled` and `updateNow()`.

Tests: `tests/tst_spaceweather.cpp` (ctest), and `tests/service/run.sh` with a stand-in NOAA server and a stand-in NetworkManager in a container with no network.

Credits: NOAA Space Weather Prediction Center; the OVATION Prime model by P. Newell and co-workers (Johns Hopkins University Applied Physics Laboratory), its real-time version by NOAA NCEI (Machol and Redmon) and SWPC (Viereck).
