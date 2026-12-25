param([string]$Run, [string]$Name, [string]$Mode)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$csv = "$Run\comparison.csv"
if ($Mode -eq 'lightroom') {
    $developed = @{}
    foreach ($r in (Import-Csv -Encoding UTF8 -LiteralPath "$Run\lightroom\$Name\rows.csv")) {
        $developed.Add($r.photo_id,$r)
    }
    $pairs = foreach ($e in (Import-Csv -Encoding UTF8 -LiteralPath "$Run\embedded\$Name\rows.csv")) {
        $d = $developed[$e.photo_id]
        if (!$d) { throw "Missing Lightroom row for $($e.photo_id)" }
        $outcome = if ($e.render_error -or $d.render_error) { 'incomplete' }
            elseif ($e.status -eq 'species-unresolved' -or $d.status -eq 'species-unresolved') { 'unresolved' }
            elseif (!$e.labels) { 'unlabeled' }
            elseif ($e.status -eq 'match' -and $d.status -eq 'match') { 'both' }
            elseif ($e.status -eq 'match') { 'embedded' }
            elseif ($d.status -eq 'match') { 'lightroom' }
            else { 'neither' }
        [pscustomobject]@{
            batch=$Name; photo_id=$e.photo_id; file=$e.source_file; copy=$e.copy; labels=$e.labels
            outcome=$outcome; agreement=$(if ($e.suggestion -and $d.suggestion) { $e.suggestion -eq $d.suggestion })
            embedded_verdict=$e.verdict; lightroom_verdict=$d.verdict
            embedded_verdict_agrees=$e.verdict_agrees; lightroom_verdict_agrees=$d.verdict_agrees
            embedded=$e.suggestion; lightroom=$d.suggestion
            embedded_rejected=$e.rejected; lightroom_rejected=$d.rejected
            embedded_score=$e.score; lightroom_score=$d.score
            embedded_regions=$e.regions; lightroom_regions=$d.regions
            embedded_rank=$e.whole_top5_rank; lightroom_rank=$d.whole_top5_rank
            embedded_error=$e.render_error; lightroom_error=$d.render_error
        }
    }
    $pairs | Export-Csv -LiteralPath $csv -Append -NoTypeInformation -Encoding UTF8
}
$summary = ''
if (Test-Path -LiteralPath $csv) {
    $counts = @{unresolved=0; both=0; embedded=0; lightroom=0; neither=0; unlabeled=0; incomplete=0}
    Import-Csv -Encoding UTF8 -LiteralPath $csv | ForEach-Object { $counts[$_.outcome]++ }
    $n = $counts.both + $counts.embedded + $counts.lightroom + $counts.neither
    $summary = @"
<h2>$n complete pairs with scientific labels</h2>
<p>Both matched $($counts.both) &middot; NEF only $($counts.embedded) &middot; Lightroom only $($counts.lightroom) &middot; Neither $($counts.neither)</p>
<p>Species unresolved $($counts.unresolved) &middot; Unlabeled pairs $($counts.unlabeled) &middot; Incomplete pairs $($counts.incomplete)</p>
<p><a href="comparison.csv">Compare predictions by photo</a></p>
"@
}
$lr = if (Test-Path -LiteralPath "$Run\lightroom\index.html") {
    '<a href="lightroom/index.html">Lightroom edits</a>'
} else { 'Lightroom results pending' }
$html = @"
<!doctype html><meta charset=utf-8><title>Birdpipe comparison</title>
<style>body{font:18px system-ui;margin:4em;color:#173b39}a{color:#006657}</style>
<h1>Birdpipe | Camera and Lightroom</h1>
<p><a href="embedded/index.html">NEF embedded JPEG</a> &nbsp; $lr</p>
$summary
"@
[IO.File]::WriteAllText("$Run\index.html", $html, $utf8)
