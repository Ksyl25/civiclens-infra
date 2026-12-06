param(
    [switch] $PlanOnly,
    [switch] $Destroy
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

Push-Location $PSScriptRoot
try {
    $env:TF_VAR_subscription_id = az account show --query id -o tsv
    if (-not $env:TF_VAR_subscription_id) { throw 'Sélectionnez un abonnement dans Azure CLI.' }
    $key = [byte[]]::new(32)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($key)
    $env:TF_VAR_tracking_key = [Convert]::ToBase64String($key)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($key)
    $env:TF_VAR_operator_key = [Convert]::ToBase64String($key)
    [Array]::Clear($key, 0, $key.Length)

    $planArguments = @('-input=false', '-var-file=prod.tfvars', '-out=prod.tfplan')
    if ($Destroy) { $planArguments += '-destroy' }
    terraform plan @planArguments
    if (-not $PlanOnly -and (Read-Host 'Saisir APPLIQUER après lecture du plan') -ceq 'APPLIQUER') {
        terraform apply '-input=false' prod.tfplan
    }
} finally {
    Remove-Item Env:TF_VAR_tracking_key -ErrorAction SilentlyContinue
    Remove-Item Env:TF_VAR_operator_key -ErrorAction SilentlyContinue
    Pop-Location
}
