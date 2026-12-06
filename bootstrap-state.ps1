$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$subscription = az account show --query id -o tsv
if (-not $subscription) { throw 'Sélectionnez un abonnement dans Azure CLI.' }
$group = 'rg-civiclens-tfstate'
$account = 'civiclensst' + $subscription.Replace('-', '').Substring(0, 12)
$principal = az ad signed-in-user show --query id -o tsv

az group create -n $group -l francecentral --tags owner=Ksyl25 project=civiclens environment=prod -o none
az storage account create -n $account -g $group -l francecentral --sku Standard_LRS --kind StorageV2 --https-only true --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false --tags owner=Ksyl25 project=civiclens environment=prod -o none
az storage account blob-service-properties update --account-name $account -g $group --enable-versioning true --enable-delete-retention true --delete-retention-days 7 -o none
$scope = "/subscriptions/$subscription/resourceGroups/$group/providers/Microsoft.Storage/storageAccounts/$account/blobServices/default/containers/tfstate"
az storage container-rm create --name tfstate --storage-account $account --resource-group $group --public-access off -o none
$role = az role assignment list --assignee $principal --scope $scope --query "[?roleDefinitionName=='Storage Blob Data Contributor'].id | [0]" -o tsv
if (-not $role) {
    az role assignment create --assignee-object-id $principal --assignee-principal-type User --role 'Storage Blob Data Contributor' --scope $scope -o none
}
Push-Location $PSScriptRoot
try {
    terraform init -reconfigure '-input=false' "-backend-config=storage_account_name=$account" '-backend-config=container_name=tfstate' '-backend-config=key=civiclens-prod.tfstate' '-backend-config=use_azuread_auth=true'
} finally {
    Pop-Location
}
