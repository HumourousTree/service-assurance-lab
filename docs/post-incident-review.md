# Post-incident review: drill site outage (planned drill)

Blameless format. Fill in after running `./scripts/measure.sh`.

## Summary

On [date], the drill site was taken down on purpose to test detection, alerting and recovery. [One sentence on what happened and how long it lasted.]

## Impact

- Service affected: drill site only (the watched app was not touched and stayed [up]).
- Duration of outage: [minutes]

## Timeline (AEDT)

| Time | Event |
| --- | --- |
| [hh:mm] | Outage started (`drill-start.sh`) |
| [hh:mm] | First failed check |
| [hh:mm] | Alert fired / email received |
| [hh:mm] | Acknowledged, scoped (runbook steps 1–2) |
| [hh:mm] | Fix applied (`drill-stop.sh`) |
| [hh:mm] | First passing check; alert auto-resolved |

## Measures

| Measure | Result | Target |
| --- | --- | --- |
| Time to detect (first failed check − start) | [min] | ≤ 15 min (one check cycle) |
| Time to alert (alert − start) | [min] | ≤ 10 min |
| Time to recover (first pass − start) | [min] | ≤ 20 min |
| 7-day uptime, watched app | [%] | 99.9% |

## What went well

- [ ]

## What to improve

- [e.g. check every 5 min means up to 5 min blind spot; alert needs 2 locations, which adds a few minutes but avoids false alarms]

## Actions

| Action | Owner | Due |
| --- | --- | --- |
| [ ] | Subodh | [ ] |
