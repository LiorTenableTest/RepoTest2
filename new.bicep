// Repo3 (LiorRepo13nov) - main.bicep  -- SCAN ONLY, NEVER DEPLOY
// 20 intentional Azure misconfigurations (AKS / data / PaaS focus), numbered inline.
// Rename to main.bicep in the repo.
targetScope = 'resourceGroup'

param location string = resourceGroup().location
var suffix = uniqueString(resourceGroup().id)

// ---------------- AKS (1-4) ----------------
resource aks 'Microsoft.ContainerService/managedClusters@2024-02-01' = {
  name: 'aks-insecure'
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    dnsPrefix: 'aksinsecure'
    enableRBAC: false                       // MISCONF 1: Kubernetes RBAC off
    disableLocalAccounts: false             // MISCONF 4: local accounts on, no Entra ID integration
    apiServerAccessProfile: {
      enablePrivateCluster: false           // MISCONF 3: public API server, no authorizedIPRanges
    }
    networkProfile: {
      networkPlugin: 'kubenet'              // MISCONF 2: no networkPolicy
    }
    agentPoolProfiles: [
      {
        name: 'nodepool1'
        count: 1
        vmSize: 'Standard_DS2_v2'
        mode: 'System'
        osType: 'Linux'
      }
    ]
  }
}

// ---------------- Cosmos DB (5-7) ----------------
resource cosmos 'Microsoft.DocumentDB/databaseAccounts@2024-05-15' = {
  name: 'cosmos-insecure-${suffix}'
  location: location
  kind: 'GlobalDocumentDB'
  properties: {
    databaseAccountOfferType: 'Standard'
    locations: [
      { locationName: location, failoverPriority: 0 }
    ]
    publicNetworkAccess: 'Enabled'          // MISCONF 5: public endpoint
    isVirtualNetworkFilterEnabled: false    // MISCONF 6: no VNet/IP filtering
    disableLocalAuth: false                 // MISCONF 7: key-based auth allowed
  }
}

// ---------------- Redis (8-9) ----------------
resource redis 'Microsoft.Cache/redis@2023-08-01' = {
  name: 'redis-insecure-${suffix}'
  location: location
  properties: {
    sku: { name: 'Basic', family: 'C', capacity: 0 }
    enableNonSslPort: true                  // MISCONF 8: plaintext port 6379
    minimumTlsVersion: '1.0'                // MISCONF 9: weak TLS
  }
}

// ---------------- Service Bus (10-11) ----------------
resource sb 'Microsoft.ServiceBus/namespaces@2022-10-01-preview' = {
  name: 'sb-insecure-${suffix}'
  location: location
  sku: { name: 'Standard', tier: 'Standard' }
  properties: {
    minimumTlsVersion: '1.0'                // MISCONF 10: weak TLS
    publicNetworkAccess: 'Enabled'          // MISCONF 11: public endpoint
  }
}

// ---------------- PostgreSQL Flexible Server (12-14) ----------------
resource pg 'Microsoft.DBforPostgreSQL/flexibleServers@2022-12-01' = {
  name: 'pg-insecure-${suffix}'
  location: location
  sku: { name: 'Standard_B1ms', tier: 'Burstable' }
  properties: {
    version: '14'
    administratorLogin: 'pgadmin'
    administratorLoginPassword: 'P@ssw0rd1234!'   // MISCONF 14: hardcoded secret
    storage: { storageSizeGB: 32 }
    network: {
      publicNetworkAccess: 'Enabled'              // MISCONF 12: public endpoint
    }
    backup: { backupRetentionDays: 1, geoRedundantBackup: 'Disabled' }
  }
}

resource pgFw 'Microsoft.DBforPostgreSQL/flexibleServers/firewallRules@2022-12-01' = {
  parent: pg
  name: 'allow-all'
  properties: {
    startIpAddress: '0.0.0.0'                     // MISCONF 13: whole internet
    endIpAddress: '255.255.255.255'
  }
}

// ---------------- Function App (15-18) ----------------
resource fnStorage 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'stfn${suffix}'
  location: location
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: {
    allowBlobPublicAccess: true                   // MISCONF 18: public blob access allowed
  }
}

resource fnPlan 'Microsoft.Web/serverfarms@2023-01-01' = {
  name: 'plan-fn-insecure'
  location: location
  sku: { name: 'Y1', tier: 'Dynamic' }
  properties: {}
}

resource fn 'Microsoft.Web/sites@2023-01-01' = {
  name: 'fn-insecure-${suffix}'
  location: location
  kind: 'functionapp'
  properties: {
    serverFarmId: fnPlan.id
    httpsOnly: false                              // MISCONF 15: HTTP allowed
    siteConfig: {
      remoteDebuggingEnabled: true                // MISCONF 16: remote debugging on
      ftpsState: 'AllAllowed'                     // MISCONF 17: plain FTP allowed
    }
  }
}

// ---------------- Container Instance (19) ----------------
resource aci 'Microsoft.ContainerInstance/containerGroups@2023-05-01' = {
  name: 'aci-insecure'
  location: location
  properties: {
    osType: 'Linux'
    ipAddress: {
      type: 'Public'                              // MISCONF 19: public IP, no VNet
      ports: [{ port: 80, protocol: 'TCP' }]
    }
    containers: [
      {
        name: 'hello'
        properties: {
          image: 'mcr.microsoft.com/azuredocs/aci-helloworld'
          ports: [{ port: 80 }]
          resources: { requests: { cpu: 1, memoryInGB: 1 } }
        }
      }
    ]
  }
}

// ---------------- Container Registry (20) ----------------
resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: 'acrinsecure${suffix}'
  location: location
  sku: { name: 'Standard' }
  properties: {
    anonymousPullEnabled: true                    // MISCONF 20: anonymous image pull
  }
}
