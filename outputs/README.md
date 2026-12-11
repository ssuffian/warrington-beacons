# Local generated files

Use this single `outputs/` tree for generated deliverables. Do not create a
second `output/` directory. These local files are ignored by Git, except the
editor workbook in `master/`, which is tracked.

| Folder | Contents |
|---|---|
| [guides/](guides/) | Shareable PDF instructions, including the Play invitation and trader-status guides |
| [videos/](videos/README.md) | Clearly named Android and iOS store-review recordings |
| [master/](master/) | Only the current `warrington-master-review.xlsx` editor workbook |
| [tester-tracker/](tester-tracker/) | Tester tracking workbook |
| [kml-audit/](kml-audit/) | KML comparison reports and CSV exports |

Overwrite current generated files instead of accumulating FINAL, v2 or dated
copies. Retain the single current editor workbook; remove its superseded
previews and inspection exports.

Mobile release binaries stay with their native build workflows:

- Android AAB: `android/app/build/outputs/bundle/release/app-release.aab`
- Current signed iOS IPA: `ios/AppStoreAssets/Build/`

Store listing screenshots, icons and copy are maintained under
`android/PlayStoreAssets/` and `ios/AppStoreAssets/`, not in this generated tree.
