# Runbook: availability alert

**Alert:** `salab-<test>-down` (severity 1). A URL is failing availability checks from 2 or more of 3 probe locations.

| Step | Action | Target |
| --- | --- | --- |
| 1. Acknowledge | Note the alert time. Open Application Insights → Availability and confirm which test and which locations are failing. | Within 5 minutes |
| 2. Scope | One test or both? All locations or some? Check the failure detail: HTTP status (404, 5xx), timeout, or SSL. | Within 10 minutes |
| 3. Communicate | Post a first update to the service owner: what's affected, since when, next update time. | Within 15 minutes |
| 4. Restore | Drill site: run `./scripts/drill-stop.sh`. Watched app: check GitHub Pages status and the latest commit to the app's repo; roll back if a recent change caused it (owner's decision). | As fast as safely possible |
| 5. Confirm | Wait for passing checks from all locations and for the alert to auto-resolve. Tell the owner it's resolved. | |
| 6. Learn | Run `./scripts/measure.sh` and complete `docs/post-incident-review.md`. | Same day |

**Escalate** to the service owner straight away if the watched app is down for more than 15 minutes, or if the cause isn't clear after scoping.

**Never** make changes to the watched app from this lab: it's monitored read-only.
