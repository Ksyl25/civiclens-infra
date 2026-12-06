param(
    [Parameter(Mandatory)] [uri] $BaseUrl,
    [Parameter(Mandatory)] [string] $VaultName,
    [Parameter(Mandatory)] [string] $PhotoPath
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/smoke-http.ps1"
$base = $BaseUrl.AbsoluteUri.TrimEnd('/')
$endpoint = "$base/api/gestion/incidents"
$forbidden = curl.exe --silent --show-error --max-time 25 -o NUL -w '%{http_code}' $endpoint
if ($LASTEXITCODE -or $forbidden -ne '401') { throw 'L’accès sans code doit être refusé avec HTTP 401.' }

$operator = az keyvault secret show --vault-name $VaultName --name civiclens-operator-key --query value -o tsv
if ($LASTEXITCODE -or $operator.Length -ne 44) { throw 'Le code opérateur est indisponible.' }

$photo = (Get-Item -LiteralPath $PhotoPath).FullName
$report = Invoke-CivicJson @(
    "$base/api/incidents", '--form', "photo=@$photo",
    '--form-string', 'description=Vérification gestion. Trottoir endommagé.',
    '--form-string', 'latitude=50.6312', '--form-string', 'longitude=3.0612'
)
$incidentId = $report.tracking_token.Split('.')[0]
$route = $endpoint
$item = $null
for ($pageIndex = 0; $pageIndex -lt 8; $pageIndex++) {
    $page = Invoke-CivicJson @($route) $operator
    $item = $page.incidents | Where-Object id -eq $incidentId | Select-Object -First 1
    if ($item -or -not $page.next) { break }
    $route = "$endpoint`?after=$($page.next)"
}
if ($null -eq $item -or $item.latitude -ne 50.6312 -or $item.longitude -ne 3.0612) {
    throw 'La liste de gestion ne contient pas la localisation attendue.'
}

$statusUrl = "$endpoint/$incidentId/status"
foreach ($next in @('en_cours', 'resolu')) {
    $body = ConvertTo-Json @{status = $next} -Compress
    $item = Invoke-CivicJson @($statusUrl, '--request', 'PUT', '--json', $body) $operator
    if ($item.status -ne $next) { throw "Statut attendu : $next" }
}

$citizen = Invoke-CivicJson @("$base/api/incidents/current") $report.tracking_token
if ($citizen.status -ne 'resolu' -or ($citizen.history.status -join ',') -ne 'nouveau,en_cours,resolu') {
    throw 'Le suivi citoyen ne restitue pas les trois étapes.'
}
[pscustomobject]@{
    Unauthenticated = $forbidden
    Geolocation = 'verified'
    Status = $citizen.status
    HistoryCount = $citizen.history.Count
}
