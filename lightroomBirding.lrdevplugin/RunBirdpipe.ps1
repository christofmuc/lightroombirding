# Windows PowerShell 5.1. Input paths and catalog data arrive as JSON, never shell commands.
param([Parameter(Mandatory=$true)][string]$Batch)
$ErrorActionPreference = 'Stop'
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object Text.UTF8Encoding($false)
$root = Split-Path -Parent $Batch
$name = Split-Path -Leaf $Batch
if ($name -notmatch '^\d+$') { throw 'Expected a numbered batch directory.' }
$job = Get-Content -Raw -Encoding UTF8 -LiteralPath "$Batch\job.json" | ConvertFrom-Json
if ($job.canceled) { throw 'Canceled job.' }
if ($job.backend -notin 'cpu','cuda','cuda16') { throw 'Invalid backend.' }
$launcher = Get-Item -LiteralPath $job.launcher
if ($launcher.Extension -ne '.ps1') { throw 'Expected a PowerShell launcher.' }

function Write-Manifest($photos) {
    $json = ConvertTo-Json -Depth 6 -InputObject @{version=1; photos=$photos}
    [IO.File]::WriteAllText("$Batch\manifest.json", $json, $utf8)
}

$embedded = $job.mode -eq 'embedded'
$extracted = @{}
if ($embedded) {
    $sources = @(foreach ($entry in $job.photos) {
        if ($entry.original) {
            @{id=$entry.id; file=$entry.original; stream=$entry.stream; metadata=$entry.metadata}
        }
    })
    if ($sources.Count) {
        $json = ConvertTo-Json -Depth 6 -InputObject @{version=1; photos=$sources}
        [IO.File]::WriteAllText("$Batch\sources.json", $json, $utf8)
        $ErrorActionPreference = 'Continue'
        & $launcher.FullName --extract-previews "$Batch\previews" --manifest "$Batch\sources.json" 1>$null 2> "$Batch\extract.log"
        $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        $listing = "$Batch\previews\extraction.json"
        if (!(Test-Path -LiteralPath $listing)) { throw "NEF extraction failed ($code). See extract.log." }
        if ($code -ne 0 -and (Test-Path -LiteralPath "$Batch\previews\manifest.json")) {
            throw "NEF extraction failed ($code). See extract.log."
        }
        foreach ($row in (Get-Content -Raw -Encoding UTF8 -LiteralPath $listing | ConvertFrom-Json)) {
            $extracted.Add($row.id, $row)
        }
    }
    foreach ($entry in $job.photos) {
        $row = $extracted[$entry.id]
        if ($row.file) {
            if ($row.file -notmatch '^[0-9]{6}\.jpg$') { throw 'Unexpected extracted filename.' }
            $entry | Add-Member -Force NoteProperty file "$Batch\previews\$($row.file)"
            $entry.metadata = $row.metadata
        } elseif (!$entry.error) {
            $message = if ($row.error) { $row.error } else { 'No original path available' }
            $entry | Add-Member -Force NoteProperty error $message
        }
    }
}

$photos = @(foreach ($entry in $job.photos) {
    if (!$entry.file) { continue }
    $item = @{id=$entry.id; file=$entry.file; metadata=$entry.metadata}
    if ($entry.stream) { $item.stream = $entry.stream }
    $item
})
$results = @{}
$timer = [Diagnostics.Stopwatch]::StartNew()
if ($photos.Count) {
    Write-Manifest $photos
    $engineArgs = @('--backend', $job.backend, '--detector', 'mask', '--recovery-threshold', '0.15',
        '--manifest', "$Batch\manifest.json", '--report', "$Batch\report",
        '--worker-dir', (Join-Path $env:LOCALAPPDATA 'Birdpipe\Workers'))
    if ($job.place) {
        try {
            $cache = & "$PSScriptRoot\Place.ps1" -Launcher $launcher.FullName -Place $job.place -Online:([bool]$job.online)
            [IO.File]::WriteAllText("$Batch\place-source.txt", $cache, $utf8)
            Copy-Item -LiteralPath $cache -Destination "$Batch\place.json" -ErrorAction Stop
            $engineArgs += @('--occurrences', "$Batch\place.json")
        } catch {
            $warning = "Visual only. " + $_.Exception.Message
            [IO.File]::WriteAllText("$Batch\place-warning.txt", $warning, $utf8)
        }
    }
    # Windows PowerShell treats native stderr as non-terminating errors during redirection.
    $ErrorActionPreference = 'Continue'
    & $launcher.FullName @engineArgs 1>$null 2> "$Batch\engine.log"
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $timer.Stop()
    if ($code -ne 0) { throw "Engine exit $code. See engine.log." }
    $report = Get-Content -Raw -Encoding UTF8 -LiteralPath "$Batch\report\results.json" | ConvertFrom-Json
    if ($report.version -ne 1 -or $report.results.Count -ne $photos.Count) { throw 'Unexpected report.' }
    foreach ($result in $report.results) { $results.Add($result.photo_id, $result) }
    foreach ($photo in $photos) {
        $copy = $results[$photo.id].report_image
        if (!$copy -or !(Test-Path -LiteralPath "$Batch\report\$copy" -PathType Leaf)) {
            throw "Missing report copy for $($photo.id)"
        }
        $photo.file = "report/$copy"
    }
    # Keep a portable, replayable manifest after Lightroom removes the staging JPEGs.
    Write-Manifest $photos
    if ($embedded) {
        # The batch manifest is now authoritative. Drop the extractor's staging manifest.
        Remove-Item -LiteralPath "$Batch\previews\manifest.json"
        # Only disposable numbered JPEGs in this freshly created extraction directory.
        foreach ($row in $extracted.Values) {
            if ($row.file -match '^[0-9]{6}\.jpg$' -and $results.ContainsKey($row.id)) {
                Remove-Item -LiteralPath "$Batch\previews\$($row.file)"
            }
        }
    }
}

# Older exports may carry flat scientific keywords only in the original's XMP.
# Read them after inference, only for development trials. Ignore unrelated metadata.
function Get-SidecarNames($entry) {
    if (!$entry.original -or $entry.reference.copy) { return }
    try {
        $path = [IO.Path]::ChangeExtension($entry.original, '.xmp')
        if (![IO.File]::Exists($path)) { return }
        $settings = New-Object System.Xml.XmlReaderSettings
        $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $settings.MaxCharactersInDocument = 8MB
        $xml = New-Object System.Xml.XmlDocument
        $xml.XmlResolver = $null
        $reader = [Xml.XmlReader]::Create($path, $settings)
        try { $xml.Load($reader) } finally { $reader.Dispose() }
        $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('dc','http://purl.org/dc/elements/1.1/')
        $ns.AddNamespace('rdf','http://www.w3.org/1999/02/22-rdf-syntax-ns#')
        $tags = @($xml.SelectNodes('//dc:subject/rdf:Bag/rdf:li', $ns) | ForEach-Object { $_.InnerText.Trim() })
        if ($tags -notcontains 'Birds' -and (!$job.keywordRoot -or $tags -notcontains $job.keywordRoot)) { return }
        $tags | Where-Object { $_ -cmatch '^[A-Z][a-z]+ [a-z][a-z-]+( [a-z][a-z-]+)?$' } | Sort-Object -Unique
    } catch {
        Write-Warning "Unable to read XMP keywords for $($entry.id)."
    }
}

function Measure-Photo($entry) {
    $r = $results[$entry.id]
    $ref = $entry.reference
    $labels = @($ref.scientific -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $source = 'Birding'
    if (!$labels.Count) {
        $labels = @($ref.synonyms -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $source = 'keyword'
    }
    $common = if ($ref.common) { $ref.common } else { $ref.keywords }
    if (!$labels.Count -and !$common) {
        $labels = @(Get-SidecarNames $entry)
        $source = 'XMP'
    }
    $status = 'unlabeled'
    $rank = $null
    $regionHit = $null
    if (!$r) { $status = if ($embedded) { 'preview-error' } else { 'render-error' } }
    elseif ($r.non_bird.rejected) {
        $status = if ($labels.Count) { 'miss' } else { 'non-bird' }
    }
    elseif ($r.suggestion.rank -eq 'genus') {
        $status = 'species-unresolved'
    }
    elseif ($labels.Count) {
        $status = if ($labels -contains $r.suggestion.scientific) { 'match' } else { 'miss' }
    }
    if ($r -and $labels.Count) {
        $position = 0
        foreach ($candidate in ($r.suggestions | Select-Object -First 5)) {
            $position++
            if ($labels -contains $candidate.scientific) { $rank = $position; break }
        }

        $regionHit = $false
        foreach ($region in $r.regions) {
            if ($labels -contains $region.suggestion.scientific) { $regionHit = $true }
        }
    }
    $species = @($r.verdict.taxa | Where-Object { $_.scientific -and $_.rank -ne 'genus' })
    [pscustomobject]@{
        needs_review=$r.needs_review; clear_region=$r.clear_region; diagnostics=($r.diagnostics -join ', ')
        verdict_species_count=$species.Count
        verdict_any_agrees=$(if ($labels.Count -and $species.Count) { @($species | Where-Object { $labels -contains $_.scientific }).Count -gt 0 })
        batch=$name; photo_id=$entry.id; source_file=$ref.source; copy=$ref.copy
        labels=($labels -join ', '); label_common=$common
        label_source=$(if ($labels.Count) { $source } elseif ($ref.common) { 'Birding' } elseif ($common) { 'keyword' })
        surprise_types=(($r.surprises.kind | Sort-Object -Unique) -join ', ')
        surprise_species=(($r.surprises.scientific | Sort-Object -Unique) -join ', ')
        strong_surprise=@($r.surprises | Where-Object strong_crop).Count -gt 0
        verdict=$r.verdict.primary.scientific; verdict_method=$r.verdict.method
        primary_region=$r.verdict.primary_region; center_candidate=$r.verdict.center_candidate
        verdict_taxa=($r.verdict.taxa.scientific -join ', ')
        verdict_unresolved=($r.verdict.method -eq 'unresolved' -or $r.verdict.primary.rank -eq 'genus')
        verdict_agrees=$(if ($r.verdict -and $labels.Count -and $r.verdict.method -ne 'unresolved' -and $r.verdict.primary.rank -ne 'genus') { $labels -contains $r.verdict.primary.scientific })
        status=$status; suggestion=$r.suggestion.scientific; score=$r.suggestion.score
        rejected=$(if ($r.verdict) { $r.verdict.method -eq 'non_bird' } else { $r.non_bird.rejected })
        frame_rejected=$r.non_bird.rejected; frame_review=($r.frame_review_reasons -join ', ')
        non_bird_candidate=$r.non_bird.scientific; non_bird_margin=$r.non_bird.margin
        method=$r.suggestion_source; identification_rank=$r.suggestion.rank; whole_top5_rank=$rank; any_region_match=$regionHit
        regions=$(if ($r) { @($r.regions).Count }); review=($r.review_reasons -join ', ')
        detection_ms=$r.timing_ms.detection; classification_render_ms=$r.timing_ms.classification_and_rendering
        render_error=$entry.error; mode=$job.mode; extraction_ms=$extracted[$entry.id].extraction_ms
        place=$r.occurrence.place; location_status=$r.occurrence.status
        visual_leader=$(if ($r.suggestions) { $r.suggestions[0].scientific })
        changed_by_place=$(if ($r.weighted -and !$r.non_bird.rejected -and $r.suggestion.rank -ne 'genus') { $r.suggestions[0].id -ne $r.weighted[0].id })
        width=$r.width; height=$r.height
    }
}

$details = foreach ($entry in $job.photos) {
    $filename = if ($entry.original) { [IO.Path]::GetFileName($entry.original) }
        elseif ($entry.file) { [IO.Path]::GetFileName($entry.file) } else { $entry.id }
    $result = $results[$entry.id]
    $label = if ($result.verdict.method -eq 'unresolved') {
        "$($result.report_image) | Bird | Species unresolved"
    } elseif ($result.verdict.primary) {
        "$($result.report_image) | Verdict $($result.verdict.taxa.scientific -join ', ') | $($result.verdict.method)"
    } elseif ($result.non_bird.rejected) {
        "$($result.report_image) | Likely non-bird ($($result.non_bird.common) $($result.non_bird.scientific))"
    } elseif ($result.suggestion.rank -eq 'genus') {
        "$($result.report_image) | $($result.suggestion.common) ($($result.suggestion.scientific)) | Species unresolved"
    } elseif ($result) { "$($result.report_image) | $($result.suggestion.scientific)" }
        else { $entry.error }
    '<li>' + [Net.WebUtility]::HtmlEncode("$filename | $label") + '</li>'
}
$line = "Batch $name | $($photos.Count) analyzed of $($job.photos.Count)"
if ($photos.Count) { $line = "<a href='$name/report/index.html'>$line</a>" }
elseif ($embedded) { $line += ' | <strong>No usable NEFs. Birdpipe did not run.</strong>' }
else { $line += ' | <strong>Lightroom exported no photos. Birdpipe did not run.</strong> See job.json for render errors.' }
$rejected = @($results.Values | Where-Object { $_.verdict.method -eq 'non_bird' -or (!$_.verdict -and $_.non_bird.rejected) }).Count
$needsReview = @($results.Values | Where-Object needs_review).Count
$line += " | Needs review $needsReview"
$broad = @($results.Values | Where-Object { $_.verdict.method -eq 'unresolved' -or $_.verdict.primary.rank -eq 'genus' }).Count
if ($broad) { $line += " | Species unresolved $broad" }
if ($rejected) { $line += " | Likely non-birds $rejected" }
if ($job.place -and $photos.Count) {
    $applied = @($report.results | Where-Object { !$_.non_bird.rejected -and $_.occurrence.status -eq 'available' }).Count
    $changed = @($report.results | Where-Object { !$_.non_bird.rejected -and $_.suggestion.rank -ne 'genus' -and $_.weighted -and $_.suggestions[0].id -ne $_.weighted[0].id }).Count
    $resolved = $report.results[0].occurrence.place
    if (!$resolved) { $resolved = $job.place }
    $line += ' | ' + [Net.WebUtility]::HtmlEncode($resolved) + " | Weighted $applied of $($photos.Count), changed $changed top choices"
    if (!($report.results | Where-Object { $_.occurrence.status -eq 'available' }) -and !$warning) {
        $warning = 'Visual only. No matching monthly data for these photos.'
        [IO.File]::WriteAllText("$Batch\place-warning.txt", $warning, $utf8)
    }
    if ($warning) { $line += ' | ' + [Net.WebUtility]::HtmlEncode($warning) }
}
if ($job.trial) {
    $rows = @(foreach ($entry in $job.photos) { Measure-Photo $entry })
    $alerts = @(foreach ($r in $report.results) {
        foreach ($a in $r.surprises) {
            [pscustomobject]@{
                batch=$name; photo_id=$r.photo_id; image=$r.report_image; region=$a.region
                place=$r.occurrence.place; month=$r.metadata.month; kind=$a.kind
                scientific=$a.scientific; common=$a.common; strong_crop=$a.strong_crop
                visual_score=$a.visual_score; visual_leader=$a.visual_leader; weighted_leader=$a.weighted_leader
                month_reports=$a.month_reports; all_months_reports=$a.annual_reports
                month_total=$r.occurrence.coverage.month_total; all_months_total=$r.occurrence.coverage.annual_total
            }
        }
    })
    if ($alerts.Count) {
        $alerts | Export-Csv -LiteralPath "$root\surprises.csv" -Append -NoTypeInformation -Encoding UTF8
    }
    $references = @{}
    foreach ($row in $rows) {
        if (!$row.label_source -or !$results.ContainsKey($row.photo_id)) { continue }
        $references[$row.photo_id] = @{
            labels=$row.labels; common=$row.label_common; filename=$row.source_file
            source=$row.label_source; status=$row.status; region=$row.any_region_match; verdict_agrees=$row.verdict_agrees; verdict_any_agrees=$row.verdict_any_agrees
        }
    }
    if ($references.Count) {
        $data = (ConvertTo-Json -InputObject $references -Depth 5 -Compress).Replace('<','\u003c')
        [IO.File]::WriteAllText("$Batch\references.json", $data, $utf8)
        $page = "$Batch\report\index.html"
        if ([IO.File]::Exists($page)) {
            $template = [IO.File]::ReadAllText($page, $utf8)
            $marker = '<script type="application/json" id="references">'
            $html = $template.Replace($marker+'{}</script>', $marker+$data+'</script>')
            [IO.File]::WriteAllText($page, $html, $utf8)
        }
    }
    if ($job.compare) {
        $rows | Export-Csv -LiteralPath "$Batch\rows.csv" -NoTypeInformation -Encoding UTF8
    }
    $rows | Export-Csv -LiteralPath "$root\evaluation.csv" -Append -NoTypeInformation -Encoding UTF8
    $stats = [pscustomobject]@{
        mode=$job.mode; extraction_ms=($extracted.Values | Measure-Object -Property extraction_ms -Sum).Sum
        batch=$name; started=$job.started; selected=$rows.Count; rendered=$photos.Count
        render_seconds=$job.renderSeconds; engine_seconds=$timer.Elapsed.TotalSeconds
        needs_review=$needsReview; unresolved=$broad; rejected=$rejected; non_bird_vectors=$report.non_bird_vectors_sha256
        worker_pid=$report.worker_pid; worker_reused=$report.worker_reused
        startup_ms=$report.startup_ms; backend=$report.backend; model=$report.model_revision
        taxonomy=$report.taxonomy_revision; detector=$report.detector_sha256
        labeled=@($rows | Where-Object { $_.labels -and $results.ContainsKey($_.photo_id) }).Count
        unusual_photos=@($rows | Where-Object surprise_types).Count
        strong_surprises=@($rows | Where-Object strong_surprise).Count
        verdict_matched=@($rows | Where-Object verdict_agrees).Count
        verdict_labeled=@($rows | Where-Object { $null -ne $_.verdict_agrees }).Count
        region_matched=@($rows | Where-Object any_region_match).Count
        matched=@($rows | Where-Object status -eq 'match').Count
        whole_top5=@($rows | Where-Object whole_top5_rank).Count
    }
    $stats | Export-Csv -LiteralPath "$root\batches.csv" -Append -NoTypeInformation -Encoding UTF8
    if ($stats.labeled) { $line += " | Verdict agreement $($stats.verdict_matched) / $($stats.verdict_labeled) | Frame $($stats.matched) / $($stats.labeled)" }
}
$links = "$root\reports.html"
[IO.File]::AppendAllText($links, "<p>$line</p><details><summary>Files and results</summary><ol>$($details -join '')</ol></details>", $utf8)
$summary = ''
if ($job.trial) {
    $batches = Import-Csv -Encoding UTF8 -LiteralPath "$root\batches.csv"
    function Total($field) { ($batches | Measure-Object -Property $field -Sum).Sum }
    $labeled = Total labeled
    $rendered = Total rendered
    $prep = if ($embedded) { 'NEF extraction ' + [math]::Round((Total extraction_ms)/1000,2) }
            else { 'Lightroom export ' + [math]::Round((Total render_seconds),1) }
    $accuracy = if ($labeled) {
        "Earlier labels are unverified. Species unresolved <strong>$(Total unresolved)</strong>. Verdict agreement on resolved labels <strong>$(Total verdict_matched) / $(Total verdict_labeled)</strong>. Frame agreement <strong>$(Total matched) / $labeled</strong>. Any region <strong>$(Total region_matched) / $labeled</strong>. Visual top five <strong>$(Total whole_top5) / $labeled</strong>."
    } elseif ($rendered) { 'No scientific labels available for comparison.' }
    else { 'No images analyzed. No predictions to evaluate.' }
    $unusual = if (Test-Path -LiteralPath "$root\surprises.csv") {
        "<p><a href='surprises.csv'>Review unusual suggestions</a> &middot; $(Total unusual_photos) photos &middot; $(Total strong_surprises) with strong crop support</p>"
    }
    $summary = @"
$unusual
<p>$(Total selected) processed &middot; $rendered analyzed &middot; $labeled with scientific labels</p>
<p>$accuracy</p>
<p>$prep s &middot;
Engine including startup $([math]::Round((Total engine_seconds),1)) s</p>
<p><a href="evaluation.csv">Per photo</a> &nbsp; <a href="batches.csv">Per batch</a></p>
"@
}
$html = @"
<!doctype html><meta charset=utf-8><title>Birdpipe</title>
<style>body{font:18px system-ui;margin:4em;color:#173b39}a{color:#006657}</style>
<h1>Birdpipe | $($job.mode) review</h1>
$summary
<h2>Completed batches</h2>
$([IO.File]::ReadAllText($links, $utf8))
"@
[IO.File]::WriteAllText("$root\index.html", $html, $utf8)
if ($job.compare) {
    & "$PSScriptRoot\Compare.ps1" -Run (Split-Path -Parent $root) -Name $name -Mode $job.mode
}
[IO.File]::WriteAllText("$Batch\processed.txt", [string]$photos.Count, $utf8)
