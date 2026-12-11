# Warrington Talking Trails — App Store submission package

This folder contains the assets and copy for the existing Lions Pride Park App
Store listing. The listing copy and review notes were prepared for the 2.0.1
submission and still apply. The current build is recorded in
[`server/api/app-builds.json`](../../server/api/app-builds.json); its signed IPA
is the only IPA kept in `Build/`.

## Ready now

- Build `2.3.0 (20261209.2)` pins JSON and KML loading to API v5 and was
  uploaded on December 11, 2026.
- The release target uses bundle ID `org.warringtontownship.lionspride` and
  Warrington Township team `ZA7MADZY65`.
- Three reviewed 6.9-inch iPhone screenshots: `Screenshots-6.9-inch/`
- 1024×1024 RGB app icon: `AppIcon-1024.png`
- Copy-and-paste listing text: `Metadata/`
- Product page header and search results illustrations: `CreativeAssets/`
- App Review and privacy answers: `Metadata/`
- Public-page source files: `Web/`

## Public pages

The cross-platform privacy policy and support page were deployed and verified
on September 16, 2026:

- `https://trails.warringtoneac.org/privacy.html`
- `https://trails.warringtoneac.org/support.html`

## Final actions in App Store Connect

1. Wait for the uploaded build to finish processing, then select it for the
   matching version of Lions Pride Park.
2. Paste the files in `Metadata/` into the matching fields.
3. Upload the three screenshots in filename order to the 6.9-inch iPhone slot.
4. Complete App Privacy, age rating, content rights, pricing/availability,
   export compliance, and App Review contact information using the prepared notes.
5. Resolve every item marked **OWNER ACTION** in `Metadata/submission-checklist.md`.
6. Click **Add for Review**, open the draft submission, then click
   **Submit for Review**.

The app is iPhone-only, so no iPad screenshots are required. The screenshots
are 1320×2868 PNGs without transparency, an accepted 6.9-inch size.

## Apple references

- [App information fields](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information)
- [Version metadata fields and limits](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information)
- [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
- [Submit an app for review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app)
