# Validate trail data

Open the [publishing dashboard](https://trails.warringtoneac.org/status/) and
choose **Check again** to validate the current master Sheet. A passing check
shows whether changes are waiting for publication or already live.

**Publish trail data** runs the same validation every 15 minutes. It saves
`report.json` as **publishing-validation**. If validation passes and data
changed, it commits the snapshot to `main` and deploys it. Maintainers can also
start it manually from GitHub Actions.

Run the same validation locally after installing
`scripts/requirements-api-contract.txt`:

```sh
python3 scripts/check_trail_data.py --api-version v5 --output-dir outputs/trail-data-check
```

Use `--source` with a saved CSV directory or workbook to check a specific
snapshot. Review the row-level findings before preparing a release.
