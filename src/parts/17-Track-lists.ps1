# ---------------------------------------------------------------------------
#  Track lists, for searching by song: fetched from MusicBrainz in the
#  background, one CD a second, after the disc photos, and kept in Tracks\.
# ---------------------------------------------------------------------------
$script:TrackScan = {
    param([string]$Mbid, [string]$Agent)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    for ($try = 0; $try -lt 2; $try++) {
        Start-Sleep -Milliseconds (1100 + 2000 * $try)   # MusicBrainz asks for one request a second
        try {
            $r = Invoke-RestMethod -Uri "https://musicbrainz.org/ws/2/release/$($Mbid)?inc=recordings&fmt=json" -UserAgent $Agent -TimeoutSec 20
            return ((@($r.media) | ForEach-Object { @($_.tracks) | ForEach-Object { [string]$_.title } }) -join "`n") + "`n"
        } catch {
            $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }   # no web status: not a web error
            if ($code -eq 404 -or $code -eq 400) { return "`n" }   # gone from MusicBrainz: nothing to search
        }
    }
    return $null
}
$script:TrackJob = $null
$script:GapsOpen = $false
$script:TrackTried = New-Object 'Collections.Generic.HashSet[string]'

function Step-Tracks {
    $job = $script:TrackJob
    if ($job) {
        if (-not $job.Handle.IsCompleted) { return }
        $out = $null
        try { $out = @($job.PS.EndInvoke($job.Handle)) | Select-Object -Last 1 } catch { Write-AppLog "Track list: $($_.Exception.Message)" }
        $job.PS.Dispose(); $script:TrackJob = $null
        if ($null -ne $out -and $job.Item.Mbid -eq $job.Mbid) {
            if (-not (Test-Path -LiteralPath $script:TrackDir)) { New-Item -ItemType Directory -Path $script:TrackDir -Force | Out-Null }
            [IO.File]::WriteAllText((Join-Path $script:TrackDir "$($job.Mbid).txt"), [string]$out, (New-Object Text.UTF8Encoding $false))
            $job.Item.TrackText = [string]$out
        }
        return
    }
    if ($script:Worker -or $script:DiscJob -or $script:GapsOpen) { return }   # look-ups, disc photos and What's missing? first
    $next = $null
    foreach ($i in $script:Items) {
        if ($i.FromMb -and $null -eq $i.TrackText -and -not $script:TrackTried.Contains($i.Mbid)) { $next = $i; break }
    }
    if (-not $next) { return }
    [void]$script:TrackTried.Add($next.Mbid)
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($script:TrackScan).AddArgument($next.Mbid).AddArgument($script:Agent)
    $script:TrackJob = @{ PS = $ps; Handle = $ps.BeginInvoke(); Item = $next; Mbid = $next.Mbid }
}

function Select-RandomCd {
    <# Pick for me: a CD at random from the ones shown, so a search narrows it down first. #>
    $shown = @([Windows.Data.CollectionViewSource]::GetDefaultView($script:Items))
    if (-not $shown.Count) { [void](Show-AppMessage $(if ($script:Items.Count) { 'No CDs match your search, so there is nothing to pick from.' } else { 'Add some CDs first.' })); return }
    $now = $script:UI.Grid.SelectedItem
    $pick = $shown | Get-Random
    if ($shown.Count -gt 1) { while ([object]::ReferenceEquals($pick, $now)) { $pick = $shown | Get-Random } }   # always a different one
    $script:UI.Grid.SelectedItem = $pick; $script:UI.Grid.ScrollIntoView($pick)
    if ($script:UI.Wall.IsVisible) { $script:UI.Wall.ScrollIntoView($pick) }
    Set-Status "How about $($pick.Artist) - $($pick.Title)$(if ($pick.Year) { " ($($pick.Year))" })$(if ($pick.Shelf) { ", $($pick.Shelf)" })? Press Pick for me again for another$(if ($shown.Count -lt $script:Items.Count) { " (picking from the $($shown.Count) your search shows)" })." 'Good'
}

