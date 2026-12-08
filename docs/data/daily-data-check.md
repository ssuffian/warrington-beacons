# Scheduled trail data check

**Check trail data** downloads the public Sheet at :23 and :53 every hour.
If the tabs and repository match the last completed check on the status page,
the run ends before validation or deployment. A previously blocked Sheet
needs another full check when the Sheet or repository changes. A validated
release that has yet to reach production is retried. Choose **Run workflow**
and **Validate even when the Sheet has not changed** for a fresh report.

The check uses one snapshot for v2 and v3. It runs the release generator's
Sheet/KML checks, then validates each successful candidate against its published
JSON schema and cross-record rules. The report includes all reported failures,
the affected API versions and, where available, the Sheet row, current value
and correction. A failed generation leaves that version's schema check pending.

Read the result in the workflow summary or download the **trail-data-check**
artifact. It contains `report.txt`, `report.json`, validation CSVs, generator
logs and any valid candidates. Failure reports combine errors repeated across
both API versions.

After a scheduled check passes, the separate **Prepare trail data release**
workflow validates a fresh snapshot and publishes changed v2 and v3 data. The
validation job itself has read-only repository permissions. Running it manually
reports validation results without starting a release.

## Enable the schedule

Merge `.github/workflows/check-trail-data.yml` and its scripts into `main`.
GitHub schedules run from the default branch and may be delayed. See
[GitHub's schedule documentation](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).

## Configure failure email

In **Repository Settings > Secrets and variables > Actions**, configure an SMTP
account authorized to send from the chosen address:

| Setting | Type | Value |
|---|---|---|
| `TRAIL_DATA_SMTP_HOST` | Variable | SMTP server hostname |
| `TRAIL_DATA_SMTP_PORT` | Variable | `465` for TLS, or `587` for STARTTLS |
| `TRAIL_DATA_EMAIL_FROM` | Variable | Authorized sender address |
| `TRAIL_DATA_EMAIL_TO` | Variable | Recipient address |
| `TRAIL_DATA_SMTP_USERNAME` | Secret | SMTP account username |
| `TRAIL_DATA_SMTP_PASSWORD` | Secret | SMTP password or provider app password |

Failed checks send the full plain-text report and workflow run link. Successful
checks send no email. Delivery errors are recorded in `email-status.txt` and the
workflow log. With missing email settings, the check still fails and saves its
report, and logs the missing setting names.

Failures during runner setup or dependency installation appear in the workflow
log. GitHub's own Actions email notifications can cover those failures; enable
**Email** and **Only notify for failed workflows** in your
[GitHub notification settings](https://github.com/settings/notifications).
See [GitHub's notification instructions](https://docs.github.com/en/subscriptions-and-notifications/how-tos/managing-github-actions-notifications).

Run **Check trail data** manually with **Validate even when the Sheet has not
changed** after configuring email to verify the report and delivery. Keep
credentials in GitHub secrets.

## Run locally

Install `scripts/requirements-api-contract.txt`, then run:

```sh
python3 scripts/check_trail_data.py --output-dir outputs/trail-data-check
```

To check a saved CSV snapshot or workbook, add
`--source outputs/beacon-validation/live-sheet` or the workbook path.
Email is sent only when `--send-failure-email` is supplied and a check fails.
