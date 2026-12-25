# Warrington Talking Trails (Android)

## Overview

This app uses data files and images currently hosted at
https://trails.warringtoneac.org/
(GitHub Pages, deployed from the `server/` folder at the root of
this repo — see the top-level README for details)

The app pins API contract v5 (`TrailsApiService.VERSION`) and loads
`api/v5/trails.json` plus `api/v5/talking-trails.kml` from the hosted files.
The JSON includes the trail geometry, landmarks, beacon identifiers and
locations. Sheet edits that pass validation publish to these files
automatically; see [publishing trail data](../docs/data/publishing.md).

There are physical beacons installed along the trail.
They are Radius Network E4 models, that take 4 AA batteries,
and can broadcast both iBeacon (iOS) and AltBeacon (Android)
signals.  Each beacon's UUIDs, Major and Minor are recorded on its
Beacons row in the master Sheet and published on its landmark in the
data file.

In the original Lions Pride Park the beacons could be fairly
close together and it was common to read multiple ones and
need to distinguish which one you're actually close to.
On the US202 to Bradford Dam trail the beacons are farther apart.

## Landmark announcements

The app announces a landmark (in-app speech via `announceForAccessibility`, plus a
`landmark_alerts` notification) once you've been within 30m of its beacon for 3
consecutive sightings — see `HOW_IT_WORKS.md` for the full debounce rules. Beacon
scanning now runs as a **foreground service** (via AltBeacon's
`enableForegroundServiceScanning`) so it keeps working with the screen off or the
phone in a pocket, backed by an ongoing "Listening for trail landmarks" notification
shown while the Park Map or a Trail Tour is open. This adds two permissions beyond
what's listed in `HOW_IT_WORKS.md`'s Permissions section: `POST_NOTIFICATIONS`
(Android 13+, for both the ongoing scanning notification and landmark alerts — denying
it just means the app stops posting notifications, arrivals still work in-app) and
`FOREGROUND_SERVICE` (declared automatically by AltBeacon's foreground-service
scanning; no runtime prompt).

## Cloud Resources

Data files and images are served by GitHub Pages from the `server/`
folder at the root of this repo, at the township-owned domain
`trails.warringtoneac.org` (a CNAME on `warringtoneac.org`, whose
DNS is at Namecheap).  See the top-level README for how deploys and
DNS are wired.

### Hosting history

The original AWS account with the S3 bucket
`lions-pride-park-configuration` was owned by email
`info@lionspridepark.org` but that domain has been abandoned
and the email address is no longer accessible, making 2FA login
using an emailed code impossible.  The files for the original
Lions Pride app and iOS US202-to-Bradford-Dam app were there
(`lionsPrideData.json` and `202ConnectorData.json` — local copies
are now preserved in `server/`).

After that account was lost, files were hosted in Chariot sandbox
897893808641 in S3 bucket `lionspride.chariotsolutions.cloud` under
`us202/`, until hosting moved to GitHub Pages in this repo
(July 2026).

There is also a legacy Google Cloud project for a Google Maps API
Key, called "Lions Pride Android Maps" and owned by Russ Diamond
(the main Lions Club contact), with his credit card(s) on file.
Aaron Mulder has access to the API Key configuration.  **Nothing
uses it anymore and it should be shut down**: this app uses
osmdroid/OpenStreetMap, the iOS apps use Apple MapKit, and the old
Lions Pride Park Android app that needed the key was removed from
the Play Store (its listing 404s as of July 2026).  Russ or Aaron
can delete the project at console.cloud.google.com (IAM & Admin →
Settings → Shut down), which removes the billing exposure on Russ's
card.  GCP keeps a 30-day recovery window after shutdown in case
anything unexpected breaks.

## Play Store listing copy

Category: **Travel & Local**. Paste these into Play Console → Main store
listing. The short description is capped at 80 characters and the full
description at 4000; both are within limits as written. Keep them in sync
with what the app actually does — Play compares the listing against the
app's declared permissions and Data safety answers.

Data safety: hunt names and photos stay on the phone, so they are not "collected". ML Kit,
which checks hunt photos through Google Play services, does send Google device, app and
performance information; answer for it using
[Google's disclosure](https://developers.google.com/ml-kit/android-data-disclosure).

### Short description (80 char max)

```
Self-guided tour of Warrington's parks, announced as you reach each landmark.
```

### Full description

```
An independent app for visitors to Warrington Township's parks. Not an
official Warrington Township application.

Warrington Talking Trails is a self-guided tour of Lions Pride Park and the
US202 to Bradford Dam trail.
Bluetooth beacons are installed at the points of interest along both trails.
As you reach one, the app shows and announces information about it, so you
don't have to look anything up while you walk.

FEATURES

• Trail map showing every point of interest, and where you are
• 38 landmarks across the two parks, with photos and descriptions
• Trail tours listing the distance to the next stop in either direction
• Announcements as you arrive, which keep working with the screen off and
  the phone in your pocket
• Simplified Text setting for shorter, plainer descriptions
• Trail information and photos are cached on your device, so the app still
  works where there is no signal

ACCESSIBILITY

Landmark announcements are spoken through your screen reader and posted as
notifications, so the trail works for blind and low-vision visitors, and
everyone else can watch the path instead of the screen.

PRIVACY

No accounts, no ads, no analytics, no tracking. Your location is used on your
device to place you on the map and to detect nearby beacons; it is never
transmitted or shared.

REQUIREMENTS

Bluetooth turned on, and location permission granted — Android requires
location access in order to detect Bluetooth beacons. The beacons broadcast a
fixed identifier and nothing else. The app does not connect to them, and does
not scan for phones or other devices around you.

Trail information and photographs provided by Warrington Township. This app is
not affiliated with or endorsed by Warrington Township.
Map data © OpenStreetMap contributors.
```

### Why the disclaimer is there

Google Play rejected an earlier release under its Impersonation policy
("Misleading Icon") because the app icon was the official Warrington Township
seal. The seal is gone (see `design/README.md`), and the disclaimer is the
second half of the remedy Play describes — "clearly distance the app from the
entity." Leave both lines in place unless the app is genuinely published from
a township-owned developer account with permission on file, in which case the
honest wording changes.

## App Store Accounts

The iOS App Store account is "Warrington Township" and I'm not sure
who owns it.  Aaron Mulder has access to deploy new builds.

The Android Play Store account is "Warrington Parks" and owned by Andy Oles
at the township. Access to that account has been restored. The current release
is prepared for a separate new **Warrington Talking Trails** listing using
`org.warringtontownship.talkingtrails`, as requested November 4, 2026.

## Current Play release artifact

The current signed bundle is always kept at
`app/build/outputs/bundle/release/app-release.aab`. Its version code, version
name and API pin are `currentBuilds.android` in
[`server/api/app-builds.json`](../server/api/app-builds.json): version code
`20`, version name `2026.12.11`, API v5, for the township listing
`org.warringtontownship.talkingtrails`. Play rejects a version code it has seen
before, even from a discarded upload; bump `versionCode` and rebuild. The namespace and source packages remain
`org.warringtontownship.parks.android`; the application ID controls the Play
listing and installed app identity.

The notes below record earlier builds' behavior changes.

Build 17 preserves the last announced landmark across brief BLE dropouts.
The same landmark rearms only after a full minute of continuous absence, then
requires three fresh sightings. Different landmarks remain eligible immediately,
subject to their own cooldown. Cooldowns use Android's monotonic elapsed clock.

Build 16 also sets foreground and background scan periods to 1.1 seconds with
no gap while a user-started foreground-service listening session is active.
This avoids AltBeacon's default five-minute background pause delaying arrival
announcements when the app is minimized or the screen is off. Scanning still
stops when its active Map/Tour/Settings consumers release it.
Verified November 11 on the Play-installed build 16 on Pixel 8a: with the app
backgrounded behind Android App info, a real transmitted iBeacon (major 17,
minor 2002) produced the Trash and Recycling arrival notification. The clean
permission-review recording is `../outputs/videos/warrington-android-foreground-service-proof.mp4`.

Build 15 removes `neverForLocation` from `BLUETOOTH_SCAN`. The app uses beacon
proximity to identify trail landmarks; Android may filter these advertisements
when that assertion is present. Location and Nearby devices permissions remain
required, and location/beacon processing stays on-device.
Verified November 10 on a Pixel 8a running Android 17: a side-by-side diagnostic
release received the physical iBeacon (major 17, minor 2002) and posted the
Trash and Recycling arrival notification. The Play-installed build 14 reported
no matching beacons with the same transmitter.

Create the initial app record and upload the first bundle through Play Console;
the Google Play Publishing API only manages apps after their initial console
setup/upload. Create it in **Warrington Parks**, with app name **Warrington
Talking Trails**, default language **English (United States)**, type **App**,
and pricing **Free**. Select **United States only** for distribution. Store copy
is above and listing graphics are under `android/PlayStoreAssets/`. Review required policy
and legal declarations in the console before submission.

The local upload key was created August 10, 2026. Its SHA-1 fingerprint is
`AD:53:E4:1A:F1:41:6F:56:D4:09:28:37:CE:8D:5A:C3:5F:4B:C2:39`.
This is a new package identity, so the old listing's upload certificate is not
required for its first upload. Enroll the new listing in Play App Signing.

The existing `org.warringtontownship.us202.android` listing and separate
`org.warringtontownship.parks.android` listing have not been deleted or
transferred. Retire the intended old listing after the replacement is available;
this new app will be a separate install, not an update for existing users.
Build `13` for the existing US202 listing and earlier build `12` for the new
listing were superseded before upload. Files under `app/build/intermediates/`
are Gradle working files and should not be kept or uploaded.

Release builds use R8 code obfuscation and resource shrinking. The targeted
rules in `app/proguard-rules.pro` preserve Gson's API models; the bundle includes
the R8 mapping for Play diagnostics. The app supports rotation and resizable
windows, and consumes system insets around its navigation and welcome screens.

Native debug symbols are requested with `ndk.debugSymbolLevel = "FULL"` so
available symbols are included in future bundles. AndroidX graphics-path 1.0.1
ships its native libraries already stripped; Gradle cannot extract debug metadata
for those libraries, so Play may still recommend a symbol upload. The current dependency has
no recoverable native symbol file. This does not affect the bundled R8 mapping
for Kotlin/Java crash reports.

## Beacon Programming

For Sheet registration, see
[Register a beacon in the spreadsheet](../docs/data/adding-a-beacon.md). Program
each frame with the UUID on the beacon's Beacons row: `iBeacon UUID` for slot 1
and `AltBeacon UUID` for slot 2. They can differ (Lions Pride's do).

You can Google for the RadBeacon E4 user manual, currently:
https://support.radiusnetworks.com/hc/en-us/articles/360021233051-RadBeacon-E4-User-Guide

First hold the button in the middle of the central grey stripe for 10s+
and then release and a blue light should start flashing, indicating
it's in programming mode.

Use the RadBeacon E app (I use iOS).  Import the Lions Pride key
from `lions-pride-beacon-key.r12` (ask Steve for this).

The main screen of the app should scan for beacons in programming mode.
Select the one to work with.  Change the key to the Lions Pride key using
the control at the top of the screen (not the drop-down in the middle)
and save.

Then select slot 1 and set it to iBeacon with the row's iBeacon UUID,
Major and Minor.  Save and select slot 2 and set it for AltBeacon with
the row's AltBeacon UUID and the same Major and Minor.  Save and set the
name of the beacon to indicate the trail and landmark and save.

Values come from the beacon's Beacons row in the master Sheet (published as
`iBeaconUUID`, `altBeaconUUID`, `beaconMajor` and `beaconMinor` on the landmark
in `api/v5/trails.json`). Majors can differ within a park. Minors are unique
across the app. Places without `beaconMinor` have no beacon.
