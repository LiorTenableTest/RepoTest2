// Repo2 (Repo2_Crea21Oct) - main.bicep  -- SCAN ONLY, NEVER DEPLOY
// 20 intentional Azure misconfigurations, numbered inline. Rename to main.bicep in the repo.
targetScope = 'resourceGroup'

param location string = resourceGroup().location
var suffix = uniqueString(resourceGroup().id)

// ---------------- Storage (1-6) ----------------
resource sa 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'stinsecure${suffix}'
  location: location
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: {
    allowBlobPublicAccess: true       // MISCONF 1: public blob access allowed
    supportsHttpsTrafficOnly: false   // MISCONF 2: HTTP allowed
    minimumTlsVersion: 'TLS1_0'       // MISCONF 3: weak TLS
    networkAcls: {
      defaultAction: 'Allow'          // MISCONF 4: open to all networks
      bypass: 'AzureServices'
    }
  }
}

resource blobSvc 'Microsoft.Storage/storageAccounts/blobServices@2023-01-01' = {
  parent: sa
  name: 'default'
  properties: {
    deleteRetentionPolicy: { enabled: false }  // MISCONF 5: blob soft delete off
  }
}

resource cont 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  parent: blobSvc
  name: 'public-data'
  properties: {
    publicAccess: 'Blob'              // MISCONF 6: anonymous container read
  }
}

// ---------------- Network (7-8) ----------------
resource nsg 'Microsoft.Network/networkSecurityGroups@2023-05-01' = {
  name: 'nsg-open'
  location: location
  properties: {
    securityRules: [
      {
        name: 'allow-ssh-any'          // MISCONF 7: SSH from anywhere
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '22'
        }
      }
      {
        name: 'allow-rdp-any'          // MISCONF 8: RDP from anywhere
        properties: {
          priority: 110
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '3389'
        }
      }
    ]
  }
}

// ---------------- Key Vault (9-10) ----------------
resource kv 'Microsoft.KeyVault/vaults@2023-02-01' = {
  name: 'kv-insecure-${take(suffix, 8)}'
  location: location
  properties: {
    tenantId: subscription().tenantId
    sku: { family: 'A', name: 'standard' }
    enableSoftDelete: false            // MISCONF 9: soft delete off
    publicNetworkAccess: 'Enabled'     // MISCONF 10: public + open ACL
    networkAcls: {
      defaultAction: 'Allow'
      bypass: 'AzureServices'
    }
    accessPolicies: []
  }
}

// ---------------- SQL (11-14) ----------------
resource sql 'Microsoft.Sql/servers@2023-05-01-preview' = {
  name: 'sql-insecure-${suffix}'
  location: location
  properties: {
    administratorLogin: 'sqladmin'
    administratorLoginPassword: 'P@ssw0rd1234!'
    publicNetworkAccess: 'Enabled'     // MISCONF 11: public endpoint
    minimalTlsVersion: '1.0'           // MISCONF 13: weak TLS
  }
}

resource sqlFw 'Microsoft.Sql/servers/firewallRules@2023-05-01-preview' = {
  parent: sql
  name: 'allow-all'
  properties: {
    startIpAddress: '0.0.0.0'          // MISCONF 12: whole internet
    endIpAddress: '255.255.255.255'
  }
}

resource sqlAudit 'Microsoft.Sql/servers/auditingSettings@2023-05-01-preview' = {
  parent: sql
  name: 'default'
  properties: {
    state: 'Disabled'                  // MISCONF 14: auditing off
  }
}

// ---------------- VM (15-17) ----------------
resource vnet 'Microsoft.Network/virtualNetworks@2023-05-01' = {
  name: 'vnet-insecure'
  location: location
  properties: {
    addressSpace: { addressPrefixes: ['10.0.0.0/16'] }
    subnets: [
      {
        name: 'default'
        properties: {
          addressPrefix: '10.0.0.0/24'
          networkSecurityGroup: { id: nsg.id }
        }
      }
    ]
  }
}

resource pip 'Microsoft.Network/publicIPAddresses@2023-05-01' = {
  name: 'pip-vm'
  location: location
  sku: { name: 'Standard' }
  properties: { publicIPAllocationMethod: 'Static' }   // MISCONF 15: VM gets public IP
}

resource nic 'Microsoft.Network/networkInterfaces@2023-05-01' = {
  name: 'nic-vm'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: { id: vnet.properties.subnets[0].id }
          publicIPAddress: { id: pip.id }
        }
      }
    ]
  }
}

resource vm 'Microsoft.Compute/virtualMachines@2023-09-01' = {
  name: 'vm-insecure'
  location: location
  properties: {
    hardwareProfile: { vmSize: 'Standard_B2s' }
    osProfile: {
      computerName: 'vminsecure'
      adminUsername: 'azureuser'
      adminPassword: 'P@ssw0rd1234!'
      linuxConfiguration: {
        disablePasswordAuthentication: false   // MISCONF 16: password SSH + hardcoded secret
      }
    }
    securityProfile: {
      encryptionAtHost: false                  // MISCONF 17: no host-based disk encryption
    }
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: '0001-com-ubuntu-server-jammy'
        sku: '22_04-lts-gen2'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        managedDisk: { storageAccountType: 'Standard_LRS' }
      }
    }
    networkProfile: {
      networkInterfaces: [{ id: nic.id }]
    }
  }
}

// ---------------- App Service (18-20) ----------------
resource plan 'Microsoft.Web/serverfarms@2023-01-01' = {
  name: 'plan-insecure'
  location: location
  sku: { name: 'B1', tier: 'Basic' }
  kind: 'linux'
  properties: { reserved: true }
}

resource app 'Microsoft.Web/sites@2023-01-01' = {
  name: 'app-insecure-${suffix}'
  location: location
  kind: 'app,linux'
  properties: {
    serverFarmId: plan.id
    httpsOnly: false                   // MISCONF 18: HTTP allowed
    siteConfig: {
      minTlsVersion: '1.0'             // MISCONF 19: weak TLS
      ftpsState: 'AllAllowed'          // MISCONF 20: plain FTP allowed
    }
  }
}
