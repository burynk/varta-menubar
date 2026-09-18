# Release Notes

## 1.1.0

- Added **Launch at Login**, including a link to System Settings when macOS approval is required.
- Redesigned the region picker as a resizable oblast/district/community tree with **Expand All**, **Collapse All**, region-type labels, and ranked search results. Search rows separate place names from ancestry, with neutral type labels and exact city matches first (including Kyiv). Search supports both Ukrainian and Latin names. Clearing search restores the previous tree expansion; outdated search results no longer replace newer ones. Tree controls are hidden while searching, and footer buttons remain separated at the minimum window size.
- Added distinct **Red alert** and **Yellow alert** states alongside **Partial alert**, **No alert**, and **Unavailable**.
- Fixed detection of alerts confined to child regions by combining the selected-region response with the active-alert feed. Invalid or failed responses show **Unavailable** instead of an unverified all-clear.
- Improved alert deduplication and timestamps: start times use alert-level creation times when available; end times reflect when the app observes the all-clear, including polling and service delays.
- Kept automatic polling active while the menu is open. Failed startup region loads now retry automatically after 30 seconds and support manual retry.
- Refreshed notification permissions after changes in System Settings, before notification delivery, and when opening the menu or returning to the app.
- Corrected Ukrainian-to-Latin transliteration, including word-initial letters, apostrophes, and the зг combination.
- Added isolated regression tests for alert handling, silent baselines, notification permissions, startup recovery, login-item controls, transliteration, and picker behavior/layout in English and Ukrainian.
- Aligned the app bundle version with the release version.

Requires macOS 13 or later. The downloadable app is built for Apple Silicon, ad-hoc signed, and not notarized. See the README for installation instructions.

This independent app is not an official emergency service or warning system. Always follow instructions from official Ukrainian authorities and local emergency services.

## 1.0.0

- Monitors air-raid alerts for any selected Ukrainian oblast, district, or community via the `siren.pp.ua` wrapper around UkraineAlarm.
- Shows `Alert`, `Partial alert`, `No alert`, or `Unavailable` in the macOS menu bar.
- Refreshes every 30 seconds and supports manual refresh.
- Sends local notifications when an alert starts or ends, after an initial silent baseline.
- Persists the selected region and transition state across restarts.
- Region picker prioritizes towns and uses proper Ukrainian–Latin transliteration (Kyiv, Pavlohrad, hromada). Distinguishes Kyiv city from Kyiv oblast.
- Ships as an unsigned, architecture-native Objective-C app bundle for macOS 13 or later. The current Apple Silicon release requires the macOS unidentified-developer override described in the README.

This independent app is not an official emergency service or warning system. Always follow instructions from official Ukrainian authorities and local emergency services.
