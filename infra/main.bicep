// Service assurance lab: availability monitoring, alerting and an incident drill target.
// Everything here only READS the monitored URLs (HTTP GET); nothing is deployed to or changed on them.

@description('Azure region for the monitoring resources.')
param location string = resourceGroup().location

@description('Short prefix for resource names (lowercase letters and digits).')
param prefix string = 'salab'

@description('Production-like app to watch read-only, e.g. the GitHub Pages crew allocation app.')
param watchedAppUrl string

@description('Drill target: the static test page whose outage we simulate.')
param drillSiteUrl string

@description('Email address that receives alerts (passed at deploy time, never committed).')
param alertEmail string

@description('How often each location checks each URL, in seconds (900 = every 15 minutes, a third of the cost of 5-minute checks).')
@allowed([300, 600, 900])
param checkFrequencySeconds int = 900

@description('Run the drill site check? Off by default: switch on only while practising an outage drill.')
param drillCheckEnabled bool = false

@description('Text that must appear on the app page for a check to pass (catches a blank or broken page that still returns 200).')
param watchedAppMustContain string = 'Daily Crew Allocation'

// Probe locations: Sydney, Singapore, Hong Kong. Three locations let the alert ignore a single flaky probe.
var probeLocations = [
  { Id: 'emea-au-syd-edge' }
  { Id: 'apac-sg-sin-azr' }
  { Id: 'apac-hk-hkn-azr' }
]

resource workspace 'Microsoft.OperationalInsights/workspaces@2022-10-01' = {
  name: '${prefix}-logs'
  location: location
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: 30
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: '${prefix}-insights'
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: workspace.id
  }
}

var tests = [
  { key: 'watched-app', name: 'Crew allocation app (read-only)', url: watchedAppUrl, enabled: true, mustContain: watchedAppMustContain }
  { key: 'drill-site', name: 'Drill site', url: drillSiteUrl, enabled: drillCheckEnabled, mustContain: '' }
]

resource webTests 'Microsoft.Insights/webtests@2022-06-15' = [for t in tests: {
  name: '${prefix}-${t.key}'
  location: location
  kind: 'standard'
  tags: {
    'hidden-link:${appInsights.id}': 'Resource'
  }
  properties: {
    SyntheticMonitorId: '${prefix}-${t.key}'
    Name: t.name
    Enabled: t.enabled
    Frequency: checkFrequencySeconds
    Timeout: 30
    Kind: 'standard'
    RetryEnabled: true
    Locations: probeLocations
    Request: {
      RequestUrl: t.url
      HttpVerb: 'GET'
      ParseDependentRequests: false
    }
    ValidationRules: {
      ExpectedHttpStatusCode: 200
      SSLCheck: true
      SSLCertRemainingLifetimeCheck: 7
      ContentValidation: empty(t.mustContain) ? null : {
        ContentMatch: t.mustContain
        IgnoreCase: true
        PassIfTextFound: true
      }
    }
  }
}]

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: '${prefix}-oncall'
  location: 'global'
  properties: {
    groupShortName: 'salab-oncall'
    enabled: true
    emailReceivers: [
      {
        name: 'on-call'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

// Fires when 2 of the 3 probe locations fail within one check cycle (filters out one-off network blips).
resource availabilityAlerts 'Microsoft.Insights/metricAlerts@2018-03-01' = [for (t, i) in tests: {
  name: '${prefix}-${t.key}-down'
  location: 'global'
  properties: {
    description: '${t.name} is failing availability checks from 2 or more locations.'
    severity: 1
    enabled: true
    scopes: [
      webTests[i].id
      appInsights.id
    ]
    evaluationFrequency: 'PT1M'
    windowSize: checkFrequencySeconds == 300 ? 'PT5M' : 'PT15M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.WebtestLocationAvailabilityCriteria'
      webTestId: webTests[i].id
      componentId: appInsights.id
      failedLocationCount: 2
    }
    autoMitigate: true
    actions: [
      { actionGroupId: actionGroup.id }
    ]
  }
}]

// The user-journey check (GitHub Actions, every 15 minutes in trading hours) reports here. One failed run is enough to alert:
// it means the app loaded but did not do its job.
var journeyTestName = 'User journey: roster to daily sheet'
resource journeyAlert 'Microsoft.Insights/scheduledQueryRules@2023-03-15-preview' = {
  name: '${prefix}-journey-failed'
  location: location
  properties: {
    displayName: '${prefix}-journey-failed'
    description: 'The crew allocation app loaded but the roster-to-daily-sheet journey failed.'
    severity: 1
    enabled: true
    scopes: [ appInsights.id ]
    evaluationFrequency: 'PT15M'
    windowSize: 'PT1H'
    criteria: {
      allOf: [
        {
          query: 'availabilityResults | where name == "${journeyTestName}" and tolong(success) == 0'
          timeAggregation: 'Count'
          operator: 'GreaterThanOrEqual'
          threshold: 1
          failingPeriods: { numberOfEvaluationPeriods: 1, minFailingPeriodsToAlert: 1 }
        }
      ]
    }
    autoMitigate: true
    actions: { actionGroups: [ actionGroup.id ] }
  }
}

// Heartbeat ("monitor the monitor"): GitHub may delay or skip scheduled runs, and silence looks like health.
// Alert when no journey result has arrived for 3 hours while the shop has been open long enough to expect one.
resource journeyHeartbeat 'Microsoft.Insights/scheduledQueryRules@2023-03-15-preview' = {
  name: '${prefix}-journey-silent'
  location: location
  properties: {
    displayName: '${prefix}-journey-silent'
    description: 'No user-journey result for 3 hours during GYG Rhodes trading hours: the journey check itself has stopped reporting.'
    severity: 2
    enabled: true
    scopes: [ appInsights.id ]
    evaluationFrequency: 'PT1H'
    windowSize: 'PT3H'
    criteria: {
      allOf: [
        {
          query: 'let h = hourofday(datetime_utc_to_local(now(), "Australia/Sydney")); availabilityResults | where name == "${journeyTestName}" | summarize n = count() | where n == 0 and h >= 10 and h <= 22'
          timeAggregation: 'Count'
          operator: 'GreaterThanOrEqual'
          threshold: 1
          failingPeriods: { numberOfEvaluationPeriods: 1, minFailingPeriodsToAlert: 1 }
        }
      ]
    }
    autoMitigate: true
    actions: { actionGroups: [ actionGroup.id ] }
  }
}

// Service report (Azure workbook): uptime, speed and journey results, counted in trading hours only.
var appFilter = '(name startswith "Crew allocation app" or name startswith "Watched app")'
var inHours = 'extend Local = datetime_utc_to_local(timestamp, "Australia/Sydney") | where hourofday(Local) >= {OpenHour} and hourofday(Local) < {CloseHour}'
var workbookContent = {
  version: 'Notebook/1.0'
  items: [
    {
      type: 1
      name: 'intro'
      content: { json: '## Crew allocation app: service report\nRead-only checks of the live app used at GYG Rhodes. Uptime and speed come from Azure Monitor checks every 15 minutes from Sydney, Singapore and Hong Kong. The user journey runs every 15 minutes in trading hours: it opens the app in a fresh browser, pastes a made-up roster and checks the daily sheet fills in. Figures count **trading hours only**: GYG Rhodes trades 7am to 10pm every day (Rhodes Waterside listing). Change below if that changes.' }
    }
    {
      type: 9
      name: 'params'
      content: {
        version: 'KqlParameterItem/1.0'
        parameters: [
          {
            id: '6f0e1c55-0001-4b1a-9d10-000000000001'
            version: 'KqlParameterItem/1.0'
            name: 'TimeRange'
            label: 'Period'
            type: 4
            isRequired: true
            value: { durationMs: 604800000 }
            typeSettings: {
              selectableValues: [ { durationMs: 86400000 }, { durationMs: 604800000 }, { durationMs: 2592000000 } ]
              allowCustom: true
            }
          }
          {
            id: '6f0e1c55-0002-4b1a-9d10-000000000002'
            version: 'KqlParameterItem/1.0'
            name: 'OpenHour'
            label: 'Opens (hour, 24h)'
            type: 1
            isRequired: true
            value: '7'
          }
          {
            id: '6f0e1c55-0003-4b1a-9d10-000000000003'
            version: 'KqlParameterItem/1.0'
            name: 'CloseHour'
            label: 'Closes (hour, 24h)'
            type: 1
            isRequired: true
            value: '22'
          }
        ]
      }
    }
    {
      type: 3
      name: 'kpis'
      content: {
        version: 'KqlItem/1.0'
        query: 'let a = availabilityResults | ${inHours};\nlet lo = toscalar(availabilityResults | summarize min(timestamp));\nlet hrs = range h from bin(lo, 1h) to now() - 1h step 1h | where hourofday(datetime_utc_to_local(h, "Australia/Sydney")) >= {OpenHour} and hourofday(datetime_utc_to_local(h, "Australia/Sydney")) < {CloseHour};\nlet seen = availabilityResults | where name == "${journeyTestName}" | summarize by h = bin(timestamp, 1h) | extend got = 1;\nunion\n(a | where ${appFilter} | summarize v = round(100.0 * avg(todouble(tolong(success))), 2) | project Order = 1, Metric = "Uptime in trading hours", Value = strcat(v, "%")),\n(a | where ${appFilter} and tolong(success) == 1 | summarize v = round(avg(duration)) | project Order = 2, Metric = "Average load time", Value = strcat(v, " ms")),\n(a | where name == "${journeyTestName}" | summarize p = countif(tolong(success) == 1), n = count() | project Order = 3, Metric = "User journeys passed", Value = strcat(p, " of ", n)),\n(a | where ${appFilter} | summarize f = countif(tolong(success) == 0), n = count() | project Order = 4, Metric = "Failed checks", Value = strcat(f, " of ", n)),\n(hrs | join kind=leftouter seen on h | summarize e = count(), c = countif(got == 1) | project Order = 5, Metric = "Trading hours with a journey result", Value = strcat(c, " of ", e))\n| order by Order asc'
        size: 4
        title: 'Summary for the period'
        timeContextFromParameter: 'TimeRange'
        queryType: 0
        resourceType: 'microsoft.insights/components'
        visualization: 'tiles'
        tileSettings: {
          titleContent: { columnMatch: 'Metric', formatter: 1 }
          leftContent: { columnMatch: 'Value', formatter: 1 }
          showBorder: true
        }
      }
    }
    {
      type: 3
      name: 'daily'
      content: {
        version: 'KqlItem/1.0'
        query: 'availabilityResults | ${inHours}\n| summarize ["Uptime %"] = round(100.0 * avgif(todouble(tolong(success)), ${appFilter}), 2), ["Avg load (ms)"] = round(avgif(duration, ${appFilter} and tolong(success) == 1)), ["Checks"] = countif(${appFilter}), ["Journeys passed"] = countif(name == "${journeyTestName}" and tolong(success) == 1), ["Journey runs"] = countif(name == "${journeyTestName}"), ["Hours with a journey (of 15)"] = dcountif(bin(timestamp, 1h), name == "${journeyTestName}") by Day = startofday(Local)\n| order by Day desc | extend Day = format_datetime(Day, "yyyy-MM-dd")'
        size: 0
        title: 'Day by day (trading hours, Sydney time)'
        timeContextFromParameter: 'TimeRange'
        queryType: 0
        resourceType: 'microsoft.insights/components'
        visualization: 'table'
      }
    }
    {
      type: 3
      name: 'speed'
      content: {
        version: 'KqlItem/1.0'
        query: 'availabilityResults | where ${appFilter} and tolong(success) == 1\n| summarize ["Load time (ms)"] = avg(duration) by bin(timestamp, 1h), location\n| render timechart'
        size: 0
        title: 'Load time by checking location (all hours)'
        timeContextFromParameter: 'TimeRange'
        queryType: 0
        resourceType: 'microsoft.insights/components'
        visualization: 'timechart'
      }
    }
    {
      type: 3
      name: 'problems'
      content: {
        version: 'KqlItem/1.0'
        query: 'availabilityResults | where tolong(success) == 0 and (${appFilter} or name == "${journeyTestName}")\n| project ["Time (Sydney)"] = datetime_utc_to_local(timestamp, "Australia/Sydney"), Check = name, Location = location, Message = message\n| order by ["Time (Sydney)"] desc | take 50'
        size: 0
        title: 'Recent problems (all hours)'
        noDataMessage: 'No failed checks in this period.'
        timeContextFromParameter: 'TimeRange'
        queryType: 0
        resourceType: 'microsoft.insights/components'
        visualization: 'table'
      }
    }
  ]
  isLocked: false
  fallbackResourceIds: [ appInsights.id ]
}

resource serviceReport 'Microsoft.Insights/workbooks@2023-06-01' = {
  name: guid(resourceGroup().id, 'crew-app-service-report')
  location: location
  kind: 'shared'
  properties: {
    displayName: 'Crew allocation app - service report'
    category: 'workbook'
    sourceId: appInsights.id
    version: 'Notebook/1.0'
    serializedData: string(workbookContent)
  }
}

output appInsightsName string = appInsights.name
output appInsightsAppId string = appInsights.properties.AppId
output workspaceName string = workspace.name
