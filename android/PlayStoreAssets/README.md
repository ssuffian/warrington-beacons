# Google Play listing assets

| Play Console field | File |
|---|---|
| App icon (512 x 512) | `app-icon-512.png` |
| Feature graphic (1024 x 500) | `feature-graphic.png` |
| Phone screenshots, in order | `1-map.png`, `2-landmarks.png`, `3-tours.png`, `4-arrival.png` |
| Short description | `short-description.txt` |
| Full description | `full-description.txt` |

These are local listing assets, moved from the former root `play-listing/`
folder. Check that screenshots and copy reflect the current app and publishing
account before uploading. In particular, older description copy includes an
independent-app disclaimer; use wording appropriate to the authorized township
account. `icon-preview-sizes.png` is an inspection image, not a store upload.

Edit icon masters under [android/design](../design/README.md), then regenerate
raster assets. App review videos are together under
[outputs/videos](../../outputs/videos/README.md).

The signed Android bundle remains at
`../app/build/outputs/bundle/release/app-release.aab`.
