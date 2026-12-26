# ---------------------------------------------------------------------------
#  The disc's label: the Cover Art Archive often has a photo of the CD itself
#  (its "Medium" picture) as well as the cover. It's looked for once per CD, one
#  at a time in the background, and shown on the disc beside the cover.
# ---------------------------------------------------------------------------
$script:DiscScan = {
    param([string]$Mbid, [string]$Barcode, [string]$Dir, [string]$Agent)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    # The Medium (disc) picture of one release: its address, '' when it has none, $null when the archive couldn't be asked.
    function Get-MediumUrl([string]$Release) {
        try { $j = Invoke-RestMethod -Uri "https://coverartarchive.org/release/$Release" -UserAgent $Agent -TimeoutSec 20 }
        catch {
            $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }   # no web status: not a web error
            if ($code -eq 404 -or $code -eq 400) { return '' }
            return $null   # the archive couldn't be asked: tried again next time
        }
        $img = @($j.images | Where-Object { @($_.types) -contains 'Medium' }) | Select-Object -First 1
        if (-not $img) { return '' }
        return (@([string]$img.thumbnails.'500', [string]$img.thumbnails.large, [string]$img.image) | Where-Object { $_ } | Select-Object -First 1) -replace '^http:', 'https:'
    }
    $u = Get-MediumUrl $Mbid
    if ($null -eq $u) { return '' }
    if (-not $u -and $Barcode) {
        # None for this version: other versions with the same barcode usually have the same disc print.
        try {
            Start-Sleep -Milliseconds 1100   # MusicBrainz asks for one request a second
            $r = Invoke-RestMethod -Uri ('https://musicbrainz.org/ws/2/release/?fmt=json&limit=10&query=barcode:' + [Uri]::EscapeDataString($Barcode)) -UserAgent $Agent -TimeoutSec 20
            foreach ($rel in @($r.releases | Where-Object { $_.id -ne $Mbid -and $_.barcode -eq $Barcode } | Select-Object -First 8)) {
                $u = Get-MediumUrl ([string]$rel.id)
                if ($u) { break }
                Start-Sleep -Milliseconds 300
            }
        } catch { return '' }   # MusicBrainz couldn't be asked: no disc picture this time
    }
    if (-not $u) { return '-' }
    $file = Join-Path $Dir "$Mbid-disc.jpg"
    try { Invoke-WebRequest -Uri $u -UserAgent $Agent -OutFile $file -UseBasicParsing -TimeoutSec 30; return $file }
    catch { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue; return '' }
}
$script:DiscJob = $null
# A blank CD (the app's own drawing, assets\blank-cd.png, with a real hole), for a disc with no photo of its label.
$script:BlankDisc = $null
function Get-BlankDisc {
    if ($null -eq $script:BlankDisc) {
        $img = Get-AssetImage 'blank-cd.png'
        $script:BlankDisc = if ($img) { $b = New-Object Windows.Media.ImageBrush $img; $b.Stretch = 'Uniform'; $b.Freeze(); $b } else { Get-Brush 'Disc' }
    }
    return $script:BlankDisc
}
$script:DiscTried = New-Object 'Collections.Generic.HashSet[string]'   # this session: don't keep retrying a failed one
$script:DiscFound = 0

function Step-Disc {
    <# Called by the timer: finishes a disc look-up, or starts the next one. #>
    $job = $script:DiscJob
    if ($job) {
        if (-not $job.Handle.IsCompleted) { return }
        $out = ''
        try { $out = [string](@($job.PS.EndInvoke($job.Handle)) | Select-Object -Last 1) } catch { Write-AppLog "Disc picture: $($_.Exception.Message)" }
        $job.PS.Dispose(); $script:DiscJob = $null
        $i = $job.Item
        if ($out -and $i.Mbid -eq $job.Mbid) {
            $i.Disc = $out; $i.DiscOf = $job.Mbid; $i.DiscWhen = (Get-Date).ToString('yyyy-MM-dd'); $script:DiscFound++
            if ($out -ne '-' -and [object]::ReferenceEquals($script:UI.Grid.SelectedItem, $i)) { Show-Details }
            if ($script:DiscFound % 10 -eq 0) { Save-Catalogue }
        }
        return
    }
    if ($script:Worker -or $script:GapsOpen) { return }   # MusicBrainz look-ups (and What's missing?) first
    $next = $null
    foreach ($i in $script:Items) {
        if (-not $i.FromMb -or $script:DiscTried.Contains($i.Mbid)) { continue }
        # Not looked for yet (or for another version), or none found over a week ago (someone may have added one).
        $when = [datetime]::MinValue; [void][datetime]::TryParse([string]$i.DiscWhen, [ref]$when)
        if ($i.DiscOf -ne $i.Mbid -or ($i.Disc -eq '-' -and $when -lt (Get-Date).AddDays(-7))) { $next = $i; break }
    }
    if (-not $next) { if ($script:DiscFound) { Save-Catalogue; $script:DiscFound = 0 }; return }
    [void]$script:DiscTried.Add($next.Mbid)
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($script:DiscScan).AddArgument($next.Mbid).AddArgument([string]$next.Barcode).AddArgument($script:CoverDir).AddArgument($script:Agent)
    $script:DiscJob = @{ PS = $ps; Handle = $ps.BeginInvoke(); Item = $next; Mbid = $next.Mbid }
}

