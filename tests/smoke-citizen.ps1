param(
    [Parameter(Mandatory)] [uri] $BaseUrl,
    [Parameter(Mandatory)] [string] $PhotoPath
)

$ErrorActionPreference = 'Stop'
$base = $BaseUrl.AbsoluteUri.TrimEnd('/')

function Invoke-CivicJson([string[]] $Arguments, [string] $Token = '') {
    if ($Token) {
        $result = "header = `"Authorization: Bearer $Token`"" | curl.exe --config - --silent --show-error --fail-with-body --max-time 60 @Arguments
    } else {
        $result = curl.exe --silent --show-error --fail-with-body --max-time 60 @Arguments
    }
    if ($LASTEXITCODE) { throw "Échec HTTP ($LASTEXITCODE). $result" }
    return ($result | ConvertFrom-Json)
}

$health = Invoke-CivicJson @("$base/healthz")
if ($health.status -ne 'ok') { throw 'Contrôle de santé en échec.' }

$photo = (Get-Item -LiteralPath $PhotoPath).FullName
$created = Invoke-CivicJson @(
    "$base/api/incidents", '--form', "photo=@$photo",
    '--form-string', 'description=Vérification CivicLens. Un nid-de-poule sur la chaussée.'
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
    "$base/api/incidents/current/category", '--request', 'PUT',
    '--json', '{"category":"trottoir"}'
) $token
$verified = Invoke-CivicJson @("$base/api/incidents/current") $token
if ($verified.category -ne 'trottoir') { throw 'La correction du citoyen ne persiste pas.' }

[pscustomobject]@{
    Health = $health.status
    Analysis = $verified.analysis
    Suggestion = $verified.suggestion
    Category = $verified.category
}
if ($verified.analysis -ne 'done' -or $verified.suggestion -ne 'chaussee') {
    throw 'La correction est enregistrée, mais la suggestion attendue est absente.'
}
