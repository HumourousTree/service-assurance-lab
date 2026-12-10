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

@description('How often each location checks each URL, in seconds (300 = every 5 minutes).')
@allowed([300, 600, 900])
param checkFrequencySeconds int = 300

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
  { key: 'watched-app', name: 'Watched app (read-only)', url: watchedAppUrl }
  { key: 'drill-site', name: 'Drill site', url: drillSiteUrl }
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
    Enabled: true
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

// Fires when 2 of the 3 probe locations fail within 5 minutes (filters out one-off network blips).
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
    windowSize: 'PT5M'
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

output appInsightsName string = appInsights.name
output appInsightsAppId string = appInsights.properties.AppId
output workspaceName string = workspace.name
