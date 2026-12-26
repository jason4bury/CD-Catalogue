# ---------------------------------------------------------------------------
#  Read CD: the CD in the drive, by its MusicBrainz Disc ID. Windows reads the
#  disc's table of contents (where each track starts); the Disc ID is worked out
#  from it the way MusicBrainz does. Nothing is ripped or copied.
# ---------------------------------------------------------------------------
if (-not ('CdToc' -as [type])) {
    Add-Type @"
using System; using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class CdToc {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, IntPtr inBuf, uint inSize, byte[] outBuf, uint outSize, out uint returned, IntPtr overlapped);
    // IOCTL_CDROM_READ_TOC: the CDROM_TOC structure (4 bytes, then 8 bytes for each track and the lead-out).
    public static byte[] Read(string letter) {
        using (SafeFileHandle h = CreateFile(@"\\.\" + letter.TrimEnd('\\', ':') + ":", 0x80000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (h.IsInvalid) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            byte[] buf = new byte[804]; uint got;
            if (!DeviceIoControl(h, 0x00024000, IntPtr.Zero, 0, buf, (uint)buf.Length, out got, IntPtr.Zero)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            return buf;
        }
    }
}
"@
}

function Get-DiscId([string]$Letter) {
    <# The MusicBrainz Disc ID and track layout (toc) of the CD in a drive, from its table of contents. #>
    $b = [CdToc]::Read($Letter)
    $first = [int]$b[2]; $last = [int]$b[3]
    if ($last -lt $first -or $last -gt 99) { throw 'The disc has no tracks that can be read.' }
    $offset = @{}; $data = @{}
    for ($n = 0; $n -le ($last - $first + 1); $n++) {
        $p = 4 + 8 * $n
        $t = [int]$b[$p + 2]
        $offset[$t] = ([int]$b[$p + 5] * 60 + [int]$b[$p + 6]) * 75 + [int]$b[$p + 7]
        $data[$t] = ([int]$b[$p + 1] -band 0x04) -ne 0
    }
    $leadOut = $offset[0xAA]
    # An enhanced CD ends with a data track: MusicBrainz counts the music only, ending 11,400 frames before it.
    if ($last -gt $first -and $data[$last]) { $leadOut = $offset[$last] - 11400; $last-- }
    if (-not @($first..$last | Where-Object { -not $data[$_] }).Count) { throw 'This is a data disc, not a music CD.' }
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append($first.ToString('X2')).Append($last.ToString('X2')).Append(([int]$leadOut).ToString('X8'))
    for ($t = 1; $t -le 99; $t++) { [void]$sb.Append($(if ($t -ge $first -and $t -le $last) { ([int]$offset[$t]).ToString('X8') } else { '00000000' })) }
    $sha = [Security.Cryptography.SHA1]::Create()
    $id = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($sb.ToString()))).Replace('+', '.').Replace('/', '_').Replace('=', '-')
    $toc = (@($first, $last, $leadOut) + @($first..$last | ForEach-Object { $offset[$_] })) -join '+'
    return @{ Id = $id; Toc = $toc; Tracks = $last - $first + 1 }
}

function Read-DriveCd {
    <# Read CD: looks up the CD in the drive (the first drive with a CD in it). #>
    $drives = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'CDRom' })
    if (-not $drives.Count) { [void](Show-AppMessage "This PC has no CD drive. Scan or type the CD's barcode instead."); return }
    $ready = @($drives | Where-Object { $_.IsReady })
    if (-not $ready.Count) { Set-Status "Put a CD in the drive ($(@($drives | ForEach-Object { $_.Name.TrimEnd('\') }) -join ', ')), then press Read CD." 'Warn'; return }
    $disc = $null
    foreach ($d in $ready) {
        try { $disc = Get-DiscId $d.Name; break }
        catch { $why = $_.Exception.Message; Write-AppLog "Read CD $($d.Name): $why" }
    }
    if (-not $disc) { Set-Status "Couldn't read the CD in the drive: $why" 'Warn'; return }
    if (@($script:Pending | Where-Object { $_ -eq "disc:$($disc.Id)" }).Count) { Set-Status 'That CD is being looked up already.'; return }
    $script:Pending += "disc:$($disc.Id)"
    Write-AppLog "Read CD: Disc ID $($disc.Id), $($disc.Tracks) tracks"
    Send-Lookup @{ DiscId = $disc.Id; Toc = $disc.Toc }
    Set-Status "Looking up the CD in the drive ($($disc.Tracks) tracks)..."
}

# Scan several: barcodes are collected first, then looked up one after another.
$script:Batching = $false
$script:Batch = @()
function Update-BatchUi {
    $ui = $script:UI
    if ($script:Batching) {
        $ui.BtnBatch.Content = 'Cancel'
        $ui.BtnBatch.ToolTip = 'Stop scanning several and forget the barcodes on the list'
        $ui.BtnScan.Content = "Search ($($script:Batch.Count))"
        $ui.TxtScanNote.Text = if ($script:Batch.Count) { 'Scan the next CD, or press Search' } else { 'Scan the first CD' }
    } else {
        $ui.BtnBatch.Content = 'Scan several'
        $ui.BtnBatch.ToolTip = 'Scan a pile of CDs first, then press Search to look them all up, one after another'
        $ui.BtnScan.Content = 'Add CD'
        $ui.TxtScanNote.Text = 'Scan or type a barcode'
    }
}

function Switch-Batch {
    if (-not $script:Batching) {
        $script:Batching = $true; $script:Batch = @()
        Update-BatchUi
        Set-Status 'Scan several: scan each CD in turn. They wait on a list until you press Search (or press Enter in the empty box).'
    } else {
        if ($script:Batch.Count -and -not (Show-AppMessage "Forget the $($script:Batch.Count) barcode$(if ($script:Batch.Count -ne 1) { 's' }) you've scanned? Nothing has been looked up yet." -YesText 'Forget them' -NoText 'Keep scanning')) { return }
        $script:Batching = $false; $script:Batch = @()
        Update-BatchUi
        Set-Status 'Back to adding one CD at a time.'
    }
    $script:UI.TxtBarcode.Focus() | Out-Null
}

function Start-BatchSearch {
    if (-not $script:Batch.Count) { Set-Status 'Scan a CD first, then press Search.' 'Warn'; return }
    # Anything added or being looked up since it was scanned is left out.
    $have = @($script:Items | ForEach-Object { $_.Barcode }) + @($script:Pending)
    $list = @($script:Batch | Where-Object { $have -notcontains $_ })
    foreach ($bc in $list) { Send-Barcode $bc }
    $script:Batching = $false; $script:Batch = @()
    Update-BatchUi
    $secs = [math]::Ceiling($list.Count * 1.8)
    Set-Status "Looking up $($list.Count) CD$(if ($list.Count -ne 1) { 's' }) one after another (about $(if ($secs -lt 60) { "$secs seconds" } else { "$([math]::Ceiling($secs / 60)) minutes" })). Each appears in the list as it's found."
    $script:UI.TxtBarcode.Focus() | Out-Null
}

function Start-LookupAll {
    $todo = @($script:Items | Where-Object { $_.Album -and -not $_.Barcode -and ((-not $_.Year) -or (-not $_.Shown)) -and -not $_.Mbid })
    if (-not $todo.Count) { Set-Status 'Every CD added by hand has its details and cover (or was looked up already).'; return }
    $mins = [math]::Ceiling($todo.Count * 1.8 / 60)
    if (-not (Show-AppMessage "Look up $($todo.Count) CD$(if ($todo.Count -ne 1) { 's' }) added by hand in MusicBrainz, for the missing year, label, tracks and cover?`n`nIt takes about $mins minute$(if ($mins -ne 1) { 's' }) (MusicBrainz allows one look-up a second)." -YesText 'Look up' -NoText 'Cancel')) { return }
    foreach ($i in $todo) { Send-Lookup @{ Id = $i.Id; Artist = $i.Artist; Album = $i.Album; NeedCover = (-not $i.Shown) } }
    Set-Status "Looking up $($todo.Count) CDs..."
}

function Update-Worker {
    $w = $script:Worker
    if (-not $w) { return }
    $s = $w.Sync
    $new = @()
    [Threading.Monitor]::Enter($s.Items.SyncRoot)
    try { if ($s.Items.Count -gt $w.Taken) { $new = $s.Items.GetRange($w.Taken, $s.Items.Count - $w.Taken).ToArray(); $w.Taken = $s.Items.Count } }
    finally { [Threading.Monitor]::Exit($s.Items.SyncRoot) }
    foreach ($r in $new) {
        $j = $r.Job
        if ($j.DiscId) {
            # The CD in the drive.
            $script:Pending = @($script:Pending | Where-Object { $_ -ne "disc:$($j.DiscId)" })
            if ($r.Failed) { Write-AppLog "Disc $($j.DiscId): $($r.Error)"; Set-Status "Couldn't look the CD up just now: $($r.Error) Press Read CD again in a moment." 'Warn'; continue }
            if (-not $r.Found) {
                Set-Status "MusicBrainz doesn't know this CD from its tracks. Scan its barcode instead, or use Add by hand." 'Warn'
                [void](Show-AppMessage ("MusicBrainz doesn't know this CD from its track layout (its Disc ID is $($j.DiscId)).`n`n" +
                    "Scan or type its barcode instead, or use Add by hand. If you add it to MusicBrainz, the next person who reads it will find it."))
                continue
            }
            $dup = @($script:Items | Where-Object { $_.Mbid -eq $r.Mbid -or ($r.Barcode -and $_.Barcode -eq $r.Barcode) }) | Select-Object -First 1
            if ($dup) {
                $script:UI.Grid.SelectedItem = $dup; $script:UI.Grid.ScrollIntoView($dup)
                Set-Status "Already in your catalogue: $($dup.Artist) - $($dup.Title)." 'Warn'
                continue
            }
            $i = New-Object CdItem
            $i.Id = [guid]::NewGuid().ToString('N'); $i.Added = (Get-Date).ToString('s'); $i.Barcode = $r.Barcode
            $i.Artist = $r.Artist; $i.Album = $r.Album; $i.Year = $r.Year; $i.Label = $r.Label; $i.Country = $r.Country
            $i.Tracks = [int]$r.Tracks; $i.Discs = [int]$r.Discs; $i.Cover = $r.Cover; $i.Mbid = $r.Mbid
            $w.Added++
            Set-Status "Added $($i.Artist) - $($i.Album)$(if ($i.Year) { " ($($i.Year))" }) from the CD in the drive$(if ($r.Matches -gt 1) { ". MusicBrainz has $($r.Matches) versions with this track layout: you'll be asked which is yours" })." 'Good'
            if ($r.Versions) { $script:Versions[$i.Id] = $r.Versions; $script:ToChoose += $i.Id }
            $script:Items.Add($i)
            $script:UI.Grid.SelectedItem = $i; $script:UI.Grid.ScrollIntoView($i)
        } elseif ($j.Barcode) {
            $script:Pending = @($script:Pending | Where-Object { $_ -ne $j.Barcode })
            if ($r.Failed) {
                Write-AppLog "Barcode $($j.Barcode): $($r.Error)"
                if (-not $j.Retry) {
                    # MusicBrainz was busy: try it once more after the others.
                    $script:Pending += $j.Barcode
                    Send-Lookup @{ Barcode = $j.Barcode; Retry = $true }
                    Set-Status "MusicBrainz is busy: $($j.Barcode) will be tried again in a moment."
                } else { Set-Status "Couldn't look up $($j.Barcode) (MusicBrainz is busy). Scan it again later." 'Warn' }
                continue
            }
            $i = New-Object CdItem
            $i.Id = [guid]::NewGuid().ToString('N'); $i.Added = (Get-Date).ToString('s'); $i.Barcode = $j.Barcode
            if ($r.Found) {
                $i.Artist = $r.Artist; $i.Album = $r.Album; $i.Year = $r.Year; $i.Label = $r.Label; $i.Country = $r.Country
                $i.Tracks = [int]$r.Tracks; $i.Discs = [int]$r.Discs; $i.Cover = $r.Cover; $i.Mbid = $r.Mbid
                $w.Added++
                Set-Status "Added $($i.Artist) - $($i.Album)$(if ($i.Year) { " ($($i.Year))" })$(if ($r.Matches -gt 1) { ". MusicBrainz has $($r.Matches) versions of it: you'll be asked which is yours" })." 'Good'
                if ($r.Versions) { $script:Versions[$i.Id] = $r.Versions; $script:ToChoose += $i.Id }
            } else {
                $i.Mbid = '-'; $i.Notes = 'Barcode not found in MusicBrainz.'
                $w.Missing++
                Set-Status "$($j.Barcode) isn't in MusicBrainz. It's in the list as (not found): use Edit to type in the details." 'Warn'
            }
            $script:Items.Add($i)
            $script:UI.Grid.SelectedItem = $i; $script:UI.Grid.ScrollIntoView($i)
        } else {
            $i = @($script:Items | Where-Object { $_.Id -eq $j.Id }) | Select-Object -First 1
            if ($j.ReleaseId) {
                # Switched to the version you picked.
                if (-not $i) { continue }
                if ($r.Failed -or -not $r.Found) { Set-Status "Couldn't get that version from MusicBrainz just now. Try Choose the version again in a moment." 'Warn'; continue }
                $i.Artist = $r.Artist; $i.Album = $r.Album; $i.Year = $r.Year; $i.Label = $r.Label; $i.Country = $r.Country
                $i.Tracks = [int]$r.Tracks; $i.Discs = [int]$r.Discs; $i.Mbid = $r.Mbid
                if ($r.Cover) { $i.Cover = $r.Cover }
                Set-Status "Changed $($i.Artist) - $($i.Album) to the version you picked." 'Good'
                continue
            }
            if (-not $i -or $r.Failed) { continue }
            $i.Mbid = if ($r.Mbid) { $r.Mbid } else { '-' }
            if ($r.Year -and -not $i.Year) { $i.Year = $r.Year }
            if ($r.Label -and -not $i.Label) { $i.Label = $r.Label }
            if ($r.Tracks -and -not $i.Tracks) { $i.Tracks = [int]$r.Tracks }
            if ($r.Cover -and -not $i.Shown) { $i.Cover = $r.Cover }
            if ($r.Found) { $w.Filled++ }
        }
    }
    if ($new.Count) { Save-Catalogue; [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items).Refresh(); Update-Summary; Show-Details }
    if (-not $s.Finished) { return }
    try { $w.PS.EndInvoke($w.Handle) } catch { Write-AppLog "Look-up: $($_.Exception.Message)" }
    $w.PS.Dispose(); $script:Worker = $null
    $script:UI.Progress.Visibility = 'Hidden'
    if ($w.Filled) { Set-Status "Look-up finished: details found for $($w.Filled) CD$(if ($w.Filled -ne 1) { 's' })." }
    Write-AppLog "Look-ups done: $($w.Added) added, $($w.Missing) not found, $($w.Filled) filled in"
}

function Get-HtmlText([string]$Text) { return [Net.WebUtility]::HtmlEncode($Text) }

function Get-ThumbData([string]$Path, [int]$Size = 300) {
    <# A JPEG of the cover as a data: address, so the report is one file that works anywhere. 300 px, so
       hovering over a cover can show it big as well as small in the table. #>
    $img = Get-Picture $Path $Size
    if (-not $img) { return '' }
    try {
        $enc = New-Object Windows.Media.Imaging.JpegBitmapEncoder
        $enc.QualityLevel = 82
        $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
        $ms = New-Object IO.MemoryStream
        $enc.Save($ms)
        return 'data:image/jpeg;base64,' + [Convert]::ToBase64String($ms.ToArray())
    } catch { return '' }   # a picture that can't be read: the card has none
}

function Get-HtmlCard([CdItem]$Item) {
    <# The card shown when you hover over an album in the report: its details, and the track listing
       when More about the CD and artist has been opened for it (kept in Info\; nothing is looked up here). #>
    $h = { param($t) [Net.WebUtility]::HtmlEncode([string]$t) }
    $facts = [ordered]@{
        'Year' = $Item.Year; 'Label' = $Item.Label; 'Country' = $(if ($Item.Country) { Get-CountryName $Item.Country })
        'Genre' = $Item.Genre
        'Tracks' = $(if ($Item.Tracks) { "$($Item.Tracks)$(if ($Item.Discs -gt 1) { " on $($Item.Discs) discs" })" })
        'Barcode' = $Item.Barcode; 'Kept' = $Item.Shelf; 'Details from' = $(if ($Item.FromMb) { 'MusicBrainz' } else { 'entered by hand' }); 'Notes' = $Item.Notes
    }
    $info = $null
    if ($Item.FromMb) {
        $cache = Join-Path (Join-Path $script:DataDir 'Info') "$($Item.Mbid).json"
        if (Test-Path -LiteralPath $cache) { try { $info = Get-Content -LiteralPath $cache -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $info = $null <# a damaged saved copy: the card shows without it #> } }
    }
    if ($info -and $info.Cd) {
        if ($info.Cd.First -and $info.Cd.First -ne $info.Cd.Date) { $facts['First out'] = Format-InfoDate ([string]$info.Cd.First) }
        if (@($info.Cd.Labels).Count) { $facts['Label'] = (@($info.Cd.Labels) -join ', ') }
    }
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append("<b>$(& $h $Item.Title)</b><i>$(& $h $Item.Artist)</i><dl>")
    foreach ($k in $facts.Keys) { if ($facts[$k]) { [void]$sb.Append("<dt>$k</dt><dd>$(& $h $facts[$k])</dd>") } }
    [void]$sb.Append('</dl>')
    if ($info -and $info.Cd -and @($info.Cd.Discs).Count) {
        $discs = @($info.Cd.Discs)
        [void]$sb.Append('<ol>')
        $d = 0
        foreach ($disc in $discs) {
            $d++
            if ($discs.Count -gt 1) { [void]$sb.Append("<li class=""dh"">Disc $d$(if ($disc.Name) { ': ' + (& $h $disc.Name) })</li>") }
            foreach ($t in @($disc.Tracks)) { [void]$sb.Append("<li><span>$(& $h $t.No)</span>$(& $h $t.Title)<em>$(& $h $t.Length)</em></li>") }
        }
        [void]$sb.Append('</ol>')
    }
    return $sb.ToString()
}

function Export-Html([string]$Path, [array]$Rows, [string]$GroupBy) {
    $artists = @($Rows | Where-Object Artist | Select-Object -ExpandProperty Artist -Unique).Count
    $sb = New-Object Text.StringBuilder
    $group = $null
    foreach ($i in $Rows) {
        if ($GroupBy) {
            # A heading row for each artist (or place): its name, how many CDs and the years.
            $keyOf = if ($GroupBy -eq 'Place') { { ([string]$args[0].Shelf).Trim().ToLowerInvariant() } } else { { ([string]$args[0].Artist).Trim().ToLowerInvariant() } }
            $k = & $keyOf $i
            if ($k -ne $group) {
                $group = $k
                $theirs = @($Rows | Where-Object { (& $keyOf $_) -eq $k })
                $ys = @($theirs | ForEach-Object { $_.Year } | Where-Object { $_ -match '^\d{4}$' } | Sort-Object)
                $span = if (-not $ys.Count) { '' } elseif ($ys[0] -eq $ys[-1]) { "  ·  $($ys[0])" } else { "  ·  $($ys[0]) to $($ys[-1])" }
                $name = if ($GroupBy -eq 'Place') { if ($k) { Get-HtmlText ([string]$i.Shelf).Trim() } else { 'Place not set' } }
                        elseif ($k) { Get-HtmlText ([string]$i.Artist).Trim() } else { '(no artist)' }
                [void]$sb.AppendLine("<tr class=""grp""><td colspan=""12""><b>$name</b><span>$($theirs.Count) CD$(if ($theirs.Count -ne 1) { 's' })$span</span></td></tr>")
            }
        }
        $thumb = Get-ThumbData $i.Shown
        $cover = if ($thumb) { "<img src=""$thumb"" alt="""">" } else { '<span class="none"></span>' }
        $mb = if ($i.Mbid -and $i.Mbid -ne '-') { "<a href=""https://musicbrainz.org/release/$($i.Mbid)"">$(Get-HtmlText $i.Title)</a>" } else { Get-HtmlText $i.Title }
        $tracks = if ($i.Tracks) { [string]$i.Tracks + $(if ($i.Discs -gt 1) { " ($($i.Discs) discs)" }) } else { '' }
        [void]$sb.AppendLine("<tr><td class=""c"">$cover</td><td>$(Get-HtmlText $i.Artist)</td><td class=""al"">$mb<div class=""card"">$(Get-HtmlCard $i)</div></td><td>$(Get-HtmlText $i.Year)</td><td>$(Get-HtmlText $i.Label)</td><td>$(Get-HtmlText $i.Country)</td><td>$(Get-HtmlText $i.Genre)</td><td class=""n"">$tracks</td><td class=""bc"">$(Get-HtmlText $i.Barcode)</td><td class=""nt"">$(Get-HtmlText $i.Notes)</td><td>$(Get-HtmlText $i.Shelf)</td><td>$(if ($i.FromMb) { '<span class=""k mb"">MB</span>' } else { '<span class=""k hand"">Hand</span>' })</td></tr>")
    }
    $title = "CD catalogue, $((Get-Date).ToString('d MMMM yyyy'))"
    $html = @"
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title</title>
<style>
:root { --page:#F3F5F8; --card:#FFFFFF; --line:#D7DCE3; --ink:#1E2530; --soft:#5E6875; --accent:#1F6FBF; }
@media (prefers-color-scheme: dark) { :root { --page:#16191E; --card:#1F242B; --line:#343B45; --ink:#E6E9EE; --soft:#9AA3AE; --accent:#4C9BE8; } }
body { margin:0; padding:24px; background:var(--page); color:var(--ink); font:14px/1.4 "Segoe UI", system-ui, sans-serif; }
h1 { font-size:22px; margin:0 0 4px; } .sum { color:var(--soft); margin:0 0 16px; }
input { font:inherit; padding:7px 10px; width:min(360px, 100%); border:1px solid var(--line); border-radius:6px; background:var(--card); color:var(--ink); margin-bottom:12px; }
table { width:100%; border-collapse:collapse; background:var(--card); border:1px solid var(--line); border-radius:8px; overflow:hidden; }
th { text-align:left; color:var(--soft); font-weight:600; padding:9px 10px; border-bottom:1px solid var(--line); cursor:pointer; white-space:nowrap; user-select:none; }
td { padding:6px 10px; border-bottom:1px solid var(--line); vertical-align:middle; }
tr:last-child td { border-bottom:0; }
td.c { width:52px; } td.c img, td.c .none { width:44px; height:44px; object-fit:cover; border-radius:3px; display:block; background:var(--page); }
td.al { font-weight:600; } td.n, td.bc { white-space:nowrap; } td.nt { color:var(--soft); }
a { color:var(--accent); text-decoration:none; } a:hover { text-decoration:underline; }
.foot { color:var(--soft); margin-top:12px; font-size:12px; }
tr.grp td { background:var(--page); padding:14px 10px 6px; border-bottom:1px solid var(--line); } tr.grp b { font-size:16px; } tr.grp span { color:var(--soft); margin-left:10px; }
table.byartist th { cursor:default; }
td .card { display:none; }
#card { position:fixed; width:340px; max-height:80vh; overflow:hidden; background:var(--card); color:var(--ink); border:1px solid var(--line); border-radius:12px;
  box-shadow:0 10px 32px rgba(0,0,0,.3); padding:14px 16px; display:none; pointer-events:none; z-index:10; font-weight:400; }
#card img { float:left; width:84px; height:84px; object-fit:cover; border-radius:6px; margin:0 12px 8px 0; }
#card b { display:block; font-size:16px; } #card i { display:block; font-style:normal; color:var(--accent); margin-bottom:8px; }
#card dl { clear:both; display:grid; grid-template-columns:auto 1fr; gap:2px 12px; margin:0; } #card dt { color:var(--soft); } #card dd { margin:0; }
#card ol { list-style:none; margin:10px 0 0; padding:8px 0 0; border-top:1px solid var(--line); columns:1; font-size:13px; }
#card li { display:flex; gap:8px; } #card li span { color:var(--soft); min-width:18px; } #card li em { margin-left:auto; font-style:normal; color:var(--soft); }
#card li.dh { font-weight:600; margin-top:4px; }
#big { position:fixed; width:300px; height:300px; object-fit:cover; border-radius:10px; box-shadow:0 10px 32px rgba(0,0,0,.35); background:var(--card); display:none; pointer-events:none; z-index:9; }
td.c img { cursor:zoom-in; }
.k { display:inline-block; padding:1px 7px 2px; border-radius:8px; font-size:11px; font-weight:600; } .k.mb { background:#0C6663; color:#FFFFFF; } .k.hand { background:#F4B740; color:#2A2210; }
@media print { tr.grp { break-after:avoid; } tr.grp td { background:#eee; }
  body { padding:0; background:#fff; color:#000; } input, #big, #card { display:none !important; } table { border:0; } tr { break-inside:avoid; } }
</style></head><body>
<h1>$(Get-HtmlText $title)</h1>
<p class="sum">$($Rows.Count) CD$(if ($Rows.Count -ne 1) { 's' }) by $artists artist$(if ($artists -ne 1) { 's' })$(if ($GroupBy) { ', by ' + $GroupBy.ToLower() })</p>
<input id="q" type="search" placeholder="Search" aria-label="Search">
<table id="t"$(if ($GroupBy) { ' class="byartist"' })><thead><tr><th></th><th>Artist</th><th>Album</th><th>Year</th><th>Label</th><th>Country</th><th>Genre</th><th>Tracks</th><th>Barcode</th><th>Notes</th><th>Kept</th><th>From</th></tr></thead>
<tbody>
$($sb.ToString())</tbody></table>
<p class="foot">Made by CD Catalogue v$script:AppVersion. Details from MusicBrainz, covers from the Cover Art Archive.</p>
<script>
// Hovering over a cover shows it big beside the pointer.
var big = document.createElement('img'); big.id = 'big'; big.alt = ''; document.body.appendChild(big);
function placeBig(e) {
  var x = e.clientX + 20, y = e.clientY - 150;
  if (x + 310 > window.innerWidth) x = e.clientX - 320;
  big.style.left = Math.max(8, x) + 'px'; big.style.top = Math.max(8, Math.min(y, window.innerHeight - 310)) + 'px';
}
var tb = document.querySelector('#t tbody');
// Hovering over an album shows a card with its details (and tracks, when known).
var card = document.createElement('div'); card.id = 'card'; document.body.appendChild(card);
function placeCard(e) {
  var w = card.offsetWidth, h = card.offsetHeight, x = e.clientX + 20, y = e.clientY - 40;
  if (x + w + 10 > window.innerWidth) x = e.clientX - w - 20;
  card.style.left = Math.max(8, x) + 'px'; card.style.top = Math.max(8, Math.min(y, window.innerHeight - h - 8)) + 'px';
}
function albumCell(el) { while (el && el !== tb) { if (el.tagName === 'TD') return el.className === 'al' ? el : null; el = el.parentNode; } return null; }
tb.addEventListener('mouseover', function (e) {
  var td = albumCell(e.target); if (!td) return;
  var img = td.parentNode.querySelector('td.c img');
  card.innerHTML = (img ? '<img src="' + img.src + '" alt="">' : '') + td.querySelector('.card').innerHTML;
  card.style.display = 'block'; placeCard(e);
});
tb.addEventListener('mousemove', function (e) { if (card.style.display === 'block') { if (albumCell(e.target)) placeCard(e); else card.style.display = 'none'; } });
tb.addEventListener('mouseleave', function () { card.style.display = 'none'; big.style.display = 'none'; });
tb.addEventListener('mouseover', function (e) { if (e.target.tagName === 'IMG' && e.target.parentNode.className === 'c') { big.src = e.target.src; big.style.display = 'block'; placeBig(e); } });
tb.addEventListener('mousemove', function (e) { if (big.style.display === 'block') placeBig(e); });
tb.addEventListener('mouseout', function (e) { if (e.target.tagName === 'IMG') big.style.display = 'none'; });
var q = document.getElementById('q'), rows = Array.prototype.slice.call(document.querySelectorAll('#t tbody tr:not(.grp)'));
var grps = Array.prototype.slice.call(document.querySelectorAll('#t tbody tr.grp'));
function shownText(r) { var c = r.cloneNode(true); c.querySelectorAll('.card').forEach(function (x) { x.remove(); }); return c.textContent.toLowerCase(); }
rows.forEach(function (r) { r.dataset.find = shownText(r); });
q.addEventListener('input', function () {
  var s = q.value.toLowerCase(); rows.forEach(function (r) { r.style.display = r.dataset.find.indexOf(s) >= 0 ? '' : 'none'; });
  // By artist: an artist's heading shows while any of their CDs does.
  grps.forEach(function (g) { var n = g.nextElementSibling, any = false; while (n && !n.classList.contains('grp')) { if (n.style.display !== 'none') any = true; n = n.nextElementSibling; } g.style.display = any ? '' : 'none'; });
});
document.querySelectorAll('#t th').forEach(function (th, n) {
  if (!n || grps.length) return;   // a report by artist stays in artist order
  th.addEventListener('click', function () {
    var up = th.dataset.up !== '1'; th.dataset.up = up ? '1' : '0';
    var b = document.querySelector('#t tbody');
    rows.sort(function (x, y) { var a = x.cells[n].textContent, c = y.cells[n].textContent; return (up ? 1 : -1) * a.localeCompare(c, undefined, { numeric: true, sensitivity: 'base' }); });
    rows.forEach(function (r) { b.appendChild(r); });
  });
});
</script>
</body></html>
"@
    [IO.File]::WriteAllText($Path, $html, (New-Object Text.UTF8Encoding $false))
}

function Get-ExcelText([string]$Text, [switch]$Always) {
    <# A CSV value that Excel opens as typed. Left to itself it makes a barcode 5.02E+12, 007 a 7 and 3/4 a date, and
       runs text starting = + or - as a formula. ="..." is read as text. Excel allows 255 characters in one piece. #>
    if (-not $Text) { return '' }
    if (-not $Always -and $Text -notmatch '\d|^[\s=+\-@#]|^(true|false)$') { return $Text }
    if ($Text.Length -gt 7000) { return " $Text" }   # past Excel's limit for a formula: the space keeps it text
    $parts = for ($i = 0; $i -lt $Text.Length; $i += 255) { '"' + $Text.Substring($i, [math]::Min(255, $Text.Length - $i)).Replace('"', '""') + '"' }
    return '=' + (@($parts) -join '&')
}

function Export-List([ValidateSet('Csv', 'Html')][string]$Kind) {
    $rows = @([Windows.Data.CollectionViewSource]::GetDefaultView($script:Items))
    if (-not $rows.Count) {
        [void](Show-AppMessage $(if ($script:Items.Count) { 'No CDs match your search. Clear it to export them all.' } else { 'There are no CDs to export yet. Scan a barcode or use Add by hand first.' }))
        return
    }
    $what = if ($Kind -eq 'Csv') { 'the CSV file' } else { 'the report' }
    $how = Show-AppChoice ("Save $what with the CDs as listed (in the same order as the list), by artist (each artist's CDs together, oldest first), " +
        "or by place (where they're kept, each place's CDs by artist: a list to print and keep with them)?") 'As listed' 'By artist' $(if ($Kind -eq 'Csv') { 'Export CSV' } else { 'HTML report' }) 'By place'
    if (-not $how) { return }
    $group = @('', 'Artist', 'Place')[$how - 1]
    $byYear = @{ Expression = { if ($_.Year -match '^\d{4}$') { $_.Year } else { '9999' } } }
    if ($group -eq 'Artist') { $rows = @($rows | Sort-Object NoArtist, ArtistSort, $byYear, Album) }
    if ($group -eq 'Place') { $rows = @($rows | Sort-Object @{ Expression = { [int](-not $_.Shelf) } }, @{ Expression = { ([string]$_.Shelf).ToLowerInvariant() } }, NoArtist, ArtistSort, $byYear, Album) }
    $ext = $Kind.ToLower()
    $dlg = New-Object Microsoft.Win32.SaveFileDialog
    $dlg.Filter = if ($Kind -eq 'Csv') { 'CSV file for Excel (*.csv)|*.csv' } else { 'HTML report (*.html)|*.html' }
    $dlg.DefaultExt = ".$ext"
    $dlg.AddExtension = $true
    $dlg.FileName = "CD catalogue$(if ($group) { ' by ' + $group.ToLower() }) $((Get-Date).ToString('yyyy-MM-dd')).$ext"
    if (-not $dlg.ShowDialog($script:Window)) { return }
    if ($Kind -eq 'Html') {
        $script:Window.Cursor = 'Wait'
        try { Export-Html $dlg.FileName $rows -GroupBy $group } finally { $script:Window.Cursor = $null }
        Set-Status "Saved the report of $($rows.Count) CD$(if ($rows.Count -ne 1) { 's' }): $($dlg.FileName)" 'Good'
        if (Show-AppMessage "Saved the report of $($rows.Count) CD$(if ($rows.Count -ne 1) { 's' }).`n`nOpen it now?" -YesText 'Open' -NoText 'Close') { Start-Process $dlg.FileName }
    } else {
        $rows | Select-Object @{ n = 'Artist'; e = { Get-ExcelText $_.Artist } }, @{ n = 'Album'; e = { Get-ExcelText $_.Album } },
            @{ n = 'Year'; e = { if ($_.Year -match '^[1-9]\d{3}$') { $_.Year } else { Get-ExcelText $_.Year } } },
            @{ n = 'Label'; e = { Get-ExcelText $_.Label } }, @{ n = 'Country'; e = { Get-ExcelText $_.Country } }, @{ n = 'Genre'; e = { Get-ExcelText $_.Genre } },
            Tracks, Discs, @{ n = 'Barcode'; e = { Get-ExcelText $_.Barcode -Always } }, @{ n = 'Notes'; e = { Get-ExcelText $_.Notes } }, @{ n = 'Kept'; e = { Get-ExcelText $_.Shelf } }, @{ n = 'Details from'; e = { $_.Source } }, @{ n = 'MusicBrainz'; e = { if ($_.Mbid -and $_.Mbid -ne '-') { "https://musicbrainz.org/release/$($_.Mbid)" } } } |
            Export-Csv -LiteralPath $dlg.FileName -NoTypeInformation -Encoding UTF8
        Set-Status "Saved $($rows.Count) CD$(if ($rows.Count -ne 1) { 's' }) to $($dlg.FileName)" 'Good'
    }
}

