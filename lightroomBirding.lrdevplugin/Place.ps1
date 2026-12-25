# Cache a named region independently of any photos, dates, GPS or catalog data.
param(
    [Parameter(Mandatory=$true)][string]$Place,
    [switch]$Online,
    [string]$Cache
)
$ErrorActionPreference = 'Stop'
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object Text.UTF8Encoding($false)
$term = ($Place.Trim() -replace '\s+', ' ').ToLowerInvariant()
if (!$term -or $term.Length -gt 120) { throw 'Enter a place name of up to 120 characters.' }

# Country names and ISO codes refer to the full country. The lake rectangle
# includes the cross-border lake, its shore and the adjacent Seewinkel.
$country = $null
$admin = $null
$box = $null
if ($term -in 'austria','at',([string][char]246 + 'sterreich')) {
    $country = 'AT'
    $id = 'country-AT'
    $label = 'Austria'
} elseif ($term -in 'new hampshire','new hampshire, us','new hampshire, usa','nh, usa','nh') {
    $country = 'US'
    $admin = 'USA.30_1'
    $id = 'gadm-USA.30_1'
    $label = 'New Hampshire, USA'
} elseif ($term -in 'neusiedler see','neusiedlersee','lake neusiedl','lake neusiedler see','ferto to',('fert'+[char]337+' t'+[char]243)) {
    $id = 'neusiedler-see'
    $label = 'Neusiedler See and Seewinkel (AT/HU)'
    $box = @(47.60,47.99,16.55,17.06)
} else {
    foreach ($culture in [Globalization.CultureInfo]::GetCultures('SpecificCultures')) {
        try { $region = [Globalization.RegionInfo]::new($culture.Name) } catch { continue }
        if ($term -in $region.TwoLetterISORegionName,$region.ThreeLetterISORegionName,$region.EnglishName,$region.NativeName,$region.DisplayName) {
            $country = $region.TwoLetterISORegionName
            $id = "country-$country"
            $label = $region.EnglishName
            break
        }
    }
    if (!$country) {
        $hash = [Security.Cryptography.SHA256]::Create()
        try { $id = 'place-' + [BitConverter]::ToString($hash.ComputeHash($utf8.GetBytes($term))).Replace('-','') }
        finally { $hash.Dispose() }
    }
}
# Lightroom can inherit a different environment from a terminal. Prefer the
# Windows known folder, then the inherited cache and local offline files.
$roots = if ($Cache) { $Cache } else {
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    if ($local) { Join-Path $local 'Birdpipe\Places' }
    if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Birdpipe\Places' }
    if ($local) { Join-Path $local 'BIDPIPE\Places' }
    if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'BIDPIPE\Places' }
    Join-Path $PSScriptRoot 'Places'
}
$roots = @($roots | Select-Object -Unique)
$Cache = $roots[0]
foreach ($rootPath in $roots) {
    $candidate = Join-Path $rootPath "$id.json"
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
}
$file = Join-Path $Cache "$id.json"
if (!$Online) { throw "No local $id.json in $($roots -join ', '). Enable online lookup to populate the cache." }

function Get-Json([string]$Url) {
    $response = Invoke-WebRequest -UseBasicParsing -Uri $Url -TimeoutSec 35 -UserAgent 'LightroomBirding-Birdpipe/1.0 (local bird identification)'
    $utf8.GetString($response.RawContentStream.ToArray()) | ConvertFrom-Json
}
if (!$country -and !$box) {
    # Only use a uniquely matched name. A country suffix can disambiguate towns.
    $parts = $term.Split(',')
    $query = [Uri]::EscapeDataString($parts[0].Trim())
    $geo = Get-Json "https://geocoding-api.open-meteo.com/v1/search?name=$query&count=30&language=en"
    $places = @($geo.results | Where-Object {
        $_.name -eq $parts[0].Trim() -and ($parts.Count -eq 1 -or
            ($parts.Count -eq 2 -and $parts[1].Trim() -in $_.country,$_.country_code))
    })
    if ($places.Count -ne 1) { throw 'Place missing or ambiguous. Try a town with its country code, or a country name.' }
    $point = $places[0]
    $label = "$($point.name), $($point.admin1), $($point.country_code) (approx. 50 km square, Open-Meteo / GeoNames)"
    $lat = [double]$point.latitude
    $lon = [double]$point.longitude
    $dx = 0.225 / [Math]::Max(0.01,[Math]::Cos($lat * [Math]::PI / 180))
    if ([Math]::Abs($lon)+$dx -gt 180 -or [Math]::Abs($lat)+0.225 -gt 90) { throw 'Area crosses map boundary. Use a country.' }
    $box = @(($lat-0.225),($lat+0.225),($lon-$dx),($lon+$dx))
}
$scope = if ($admin) { "country=$country&gadm_gid=$admin" }
    elseif ($country) { "country=$country" }
    else { 'decimalLatitude={0:F4},{1:F4}&decimalLongitude={2:F4},{3:F4}' -f $box[0],$box[1],$box[2],$box[3] }
$url = "https://api.gbif.org/v1/occurrence/search?taxonKey=212&$scope&basisOfRecord=HUMAN_OBSERVATION&hasCoordinate=true&hasGeospatialIssue=false&occurrenceStatus=PRESENT&limit=0&facet=scientificName&facetLimit=1000"
$months = @{}
foreach ($month in 1..12) {
    $counts = @{}
    $offset = 0
    do {
        $data = Get-Json "$url&month=$month&facetOffset=$offset"
        if ($data.facets[0].field -ne 'SCIENTIFIC_NAME') { throw 'Unexpected GBIF response.' }
        $items = $data.facets[0].counts
        foreach ($item in $items) {
            # Fold authorship and subspecies into a binomial.
            if ($item.name -cmatch '^([A-Z][a-z]+ [a-z-]+)(?:\s|$)') {
                $counts[$Matches[1]] += [long]$item.count
            }
        }
        $offset += $items.Count
    } while ($items.Count -eq 1000 -and $offset -lt 10000)
    if ($items.Count -eq 1000) { throw 'GBIF result too large for this region.' }
    if ($counts.Count) { $months[[string]$month] = $counts }
}
if (!$months.Count) { throw 'No bird records found for this area.' }
$record = @{version=1; place=$label; source='GBIF human observations'; query=$url
    revision=[DateTime]::UtcNow.ToString('yyyy-MM-dd'); months=$months}
[IO.Directory]::CreateDirectory($Cache) | Out-Null
$temp = Join-Path $Cache ([IO.Path]::GetRandomFileName())
[IO.File]::WriteAllText($temp, (ConvertTo-Json -Depth 6 -InputObject $record -Compress), $utf8)
[IO.File]::Move($temp,$file)
return $file
