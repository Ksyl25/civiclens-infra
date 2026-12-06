function Invoke-CivicJson([string[]] $Arguments, [string] $Token = '') {
    if ($Token) {
        $result = "header = `"Authorization: Bearer $Token`"" | curl.exe --config - --silent --show-error --fail-with-body --max-time 60 @Arguments
    } else {
        $result = curl.exe --silent --show-error --fail-with-body --max-time 60 @Arguments
    }
    if ($LASTEXITCODE) { throw "Échec HTTP ($LASTEXITCODE). $result" }
    return ($result | ConvertFrom-Json)
}
