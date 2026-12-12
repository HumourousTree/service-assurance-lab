# Service assurance lab

A weekend build to practise the core of service assurance on Microsoft Azure: **watch a live service, get alerted when it breaks, restore it, and measure how fast**.

- **Monitors** the live app every 15 minutes from Sydney, Singapore and Hong Kong with Azure Monitor availability tests, and checks the page really contains the app (not just a 200 response).
- **Tests the user journey** every 15 minutes in trading hours: a GitHub Actions run opens the app in a fresh browser, pastes a made-up roster and checks the daily sheet fills in, then reports the result to Application Insights.
- **Reports** uptime, load time and journey results for trading hours only, in an Azure workbook (an SLA-style service report).
- **Alerts** by email when 2 of 3 locations fail, so a single flaky probe never pages anyone.
- **Drills** a real outage on a throwaway test page, then measures time to detect, time to alert and time to recover.
- **Learns**: a runbook for the alert and a blameless post-incident review.

The production-like service watched is my [daily crew allocation app](https://humouroustree.github.io/crew-allocation/), used in a restaurant every day. It is monitored **read-only**: one HTTP GET per check, no access to its code or hosting, and the outage drill never touches it.

```mermaid
flowchart LR
  subgraph Probes[Azure Monitor probes: Sydney, Singapore, Hong Kong]
  end
  Probes -- GET every 15 min --> App[Crew allocation app<br/>GitHub Pages, read-only]
  Probes -. only during drills .-> Drill[Drill site<br/>Azure Storage static website]
  GHA[GitHub Actions every 15 min<br/>Playwright user journey] -- made-up roster --> App
  GHA -- result --> AI
  Probes --> AI[Application Insights<br/>+ Log Analytics]
  AI --> Alert[Metric alert<br/>2 of 3 locations failing]
  Alert --> AG[Action group] --> Email[On-call email]
  AI --> Report[Workbook: service report<br/>trading hours only]
  AI --> JAlert[Log alert<br/>journey failed] --> AG
  AI --> HB[Heartbeat alert<br/>no journey result for 3 h] --> AG
  AI --> Measure[measure.sh: detect / alert / recover times, 7-day uptime]
```

## Run it (Azure Cloud Shell, about 10 minutes)

1. Get an Azure subscription, for example **Azure for Students** (free credit, sign in with your university account).
2. Open **Cloud Shell** (bash) in the Azure portal and clone this repo. While it's private, sign in to GitHub first (`gh` is preinstalled in Cloud Shell):
   ```bash
   gh auth login            # choose GitHub.com, HTTPS, login with a web browser
   gh repo clone HumourousTree/service-assurance-lab && cd service-assurance-lab
   ```
3. Deploy:
   ```bash
   ALERT_EMAIL=you@example.com ./scripts/deploy.sh
   ```
   Confirm the "added to an action group" email from Azure so alerts get through.
4. Connect the user-journey check (stores a repo secret and starts a first run):
   ```bash
   ./scripts/connect-journey.sh
   ```
5. Wait 15–30 minutes for a baseline of green checks (Application Insights → **Availability**).

## Run an incident drill

The drill site's check is off day to day, so only the real app is checked. `drill-start.sh` switches it on first and asks you to wait for a green baseline.

```bash
./scripts/drill-start.sh   # takes the DRILL SITE down and records the start time
# ... wait for the alert email, follow docs/runbook.md ...
./scripts/drill-stop.sh    # restores it and records the fix time
./scripts/measure.sh       # time to detect, time to alert, time to recover, 7-day uptime
./scripts/drill-check.sh off
```

Then fill in [`docs/post-incident-review.md`](docs/post-incident-review.md).

## Design choices

| Choice | Why |
| --- | --- |
| 3 probe locations, alert on 2 failing | Avoids false alarms from one location's network blip; costs a few minutes of detection time |
| 15-minute checks | Keeps a student budget low (each check run is billed); production would often use 1 to 5 minutes, at the cost of slower detection |
| Separate drill target | Practise real outages without risking a service people depend on |
| Infrastructure as code (Bicep) | The whole setup is reviewable, repeatable and deleted in one command |
| Content match on the page | GitHub Pages can serve a blank or broken page with a 200; the check looks for the app's title |
| User journey with made-up data | Proves the app does its job, not just that it loads; runs in a fresh browser so it never touches real roster data |
| Heartbeat on the journey check | GitHub delays or skips scheduled runs on quiet repos; silence must alert, not look like health |
| Report in trading hours only | Downtime at 3am doesn't affect the shop; the SLA that matters is while it's open |
| Auto-mitigating alert | Resolves itself once checks pass again, so the alert state reflects reality |

## Clean up

```bash
./scripts/teardown.sh   # deletes the resource group: all checks and charges stop
```

Availability tests and log data cost a small amount per check; the student credit covers a few days easily. Tear down when you're finished.
