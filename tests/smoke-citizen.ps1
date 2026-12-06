param(
    [Parameter(Mandatory)] [uri] $BaseUrl,
    [Parameter(Mandatory)] [string] $PhotoPath
)

$ErrorActionPreference = 'Stop'
$base = $BaseUrl.AbsoluteUri.TrimEnd('/')
. "$PSScriptRoot/smoke-http.ps1"

$health = Invoke-CivicJson @("$base/healthz")
if ($health.status -ne 'ok') { throw 'Contrôle de santé en échec.' }

$photo = (Get-Item -LiteralPath $PhotoPath).FullName
$created = Invoke-CivicJson @(
    "$base/api/incidents", '--form', "photo=@$photo"
)
if (-not $created.tracking_token) { throw 'Lien de suivi manquant.' }
$token = $created.tracking_token
$deadline = [DateTimeOffset]::UtcNow.AddMinutes(3)
do {
    $item = Invoke-CivicJson @("$base/api/incidents/current") $token
    if ($item.analysis -ne 'pending') { break }
    Start-Sleep -Seconds 5
} while ([DateTimeOffset]::UtcNow -lt $deadline)

$null = Invoke-CivicJson @(
    "$base/api/incidents/current", '--request', 'PATCH',
    '--json', '{"description":"Photo de vérification CivicLens","severity":"moderee","map_visible":false}'
) $token
$verified = Invoke-CivicJson @("$base/api/incidents/current") $token
if ($verified.description -ne 'Photo de vérification CivicLens') { throw 'La note du citoyen ne persiste pas.' }

[pscustomobject]@{
    Health = $health.status
    Analysis = $verified.analysis
    CaptionAvailable = [bool]$verified.ai_description
    Severity = $verified.severity
}
if ($verified.analysis -ne 'done' -or -not $verified.ai_description) {
    throw 'La note est enregistrée, mais la description Azure Vision est absente.'
}
