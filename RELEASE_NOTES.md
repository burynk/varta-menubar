# Release Notes

## 1.0.0

- Monitors air-raid alerts for any selected Ukrainian oblast, district, or community via the `siren.pp.ua` wrapper around UkraineAlarm.
- Shows `Alert`, `Partial alert`, `No alert`, or `Unavailable` in the macOS menu bar.
- Refreshes every 30 seconds and supports manual refresh.
- Sends local notifications when an alert starts or ends, after an initial silent baseline.
- Persists the selected region and transition state across restarts.
- Region picker prioritizes towns and uses proper Ukrainian–Latin transliteration (Kyiv, Pavlohrad, hromada). Distinguishes Kyiv city from Kyiv oblast.
- Ships as an unsigned, architecture-native Objective-C app bundle for macOS 13 or later. The current Apple Silicon release requires the macOS unidentified-developer override described in the README.

This independent app is not an official emergency service or warning system. Always follow instructions from official Ukrainian authorities and local emergency services.
