# ---------------------------------------------------------------------------
#  Artists: every artist with their CDs together, in year order, like a discography.
#  Names are matched without regard to case or spaces round them; "The" is skipped when sorting.
# ---------------------------------------------------------------------------
function Get-ArtistKey($Item) {
    $a = ([string]$Item.Artist).Trim()
    if (-not $a) { return '' }
    return $a.ToLowerInvariant()
}

function Get-ArtistSort([string]$Name) {
    return ($Name -replace '^(?i)the\s+', '')
}

function Update-Artists {
    <# Fills the artist list from the CDs the search shows, keeping the artist you were on. #>
    $ui = $script:UI
    $groups = @{}
    foreach ($i in [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items)) {
        $k = ([string]$i.Artist).Trim().ToLowerInvariant()   # as Get-ArtistKey, written out: this runs for every CD
        $g = $groups[$k]
        if ($null -eq $g) { $g = New-Object 'Collections.Generic.HashSet[object]'; $groups[$k] = $g }
        [void]$g.Add($i)
    }
    $script:ArtistGroups = $groups
    $rows = foreach ($k in $groups.Keys) {
        $cds = $groups[$k]
        $first = $null; foreach ($c in $cds) { $first = $c; break }
        $name = if ($k) { ([string]$first.Artist).Trim() } else { '(no artist)' }
        $years = @($cds | ForEach-Object { $_.Year } | Where-Object { $_ -match '^\d{4}$' } | Sort-Object)
        $span = if (-not $years.Count) { '' } elseif ($years[0] -eq $years[-1]) { $years[0] } else { "$($years[0]) to $($years[-1])" }
        $meta = (@("$($cds.Count) CD$(if ($cds.Count -ne 1) { 's' })", $span) | Where-Object { $_ }) -join '  ·  '
        New-Object ArtistRow -Property @{ Key = $k; Name = $name; Meta = $meta; Count = $cds.Count; Sort = (Get-ArtistSort $name) }
    }
    $rows = @($rows | Sort-Object @{ Expression = { [int](-not $_.Key) } }, @{ Expression = { $_.Sort } })   # no artist last
    # "All artists" first: every CD the search shows, by artist and then year. Artists opens on it.
    $total = 0; foreach ($k in $groups.Keys) { $total += $groups[$k].Count }
    $namedCount = @($groups.Keys | Where-Object { $_ }).Count
    $all = New-Object ArtistRow -Property @{ Key = '*'; Name = 'All artists'; Count = $total; Sort = ''
        Meta = "$total CD$(if ($total -ne 1) { 's' }) by $namedCount artist$(if ($namedCount -ne 1) { 's' })" }
    $rows = @($all) + $rows
    $script:ArtistRows = $rows
    $script:ArtistFilling = $true
    try {
        $ui.ArtistList.ItemsSource = $rows
        $named = @($rows | Where-Object { $_.Key -and $_.Key -ne '*' }).Count
        $ui.ArtCount.Text = "$named artist$(if ($named -ne 1) { 's' })"
        # All artists when Artists opens; after that the artist you were on (or the selected CD's, when
        # one picked elsewhere is by someone else), unless you're on All artists.
        $want = if ($null -eq $script:DiscoKey) { '*' } else { $script:DiscoKey }
        $sel = $ui.Grid.SelectedItem
        if ($want -ne '*' -and $sel -and $groups.ContainsKey((Get-ArtistKey $sel))) { $want = Get-ArtistKey $sel }
        $row = @($rows | Where-Object { $_.Key -eq $want }) | Select-Object -First 1
        if (-not $row -and $rows.Count) { $row = $rows[0] }
        $ui.ArtistList.SelectedItem = $row
        if ($row) { $ui.ArtistList.ScrollIntoView($row) }
    } finally { $script:ArtistFilling = $false }
    Show-Artist $row
}

function Show-Artist($Row) {
    <# One artist's CDs, oldest first, with a line about them over the covers. #>
    $ui = $script:UI
    $script:DiscoKey = if ($Row) { $Row.Key } else { $null }
    $script:DiscoSet = $null
    if ($Row -and $Row.Key -ne '*' -and $script:ArtistGroups) { $script:DiscoSet = $script:ArtistGroups[$Row.Key] }   # assigned directly: an if would unroll the set
    $everyone = $Row -and $Row.Key -eq '*'
    $ui.BtnGaps.Visibility = if ($Row -and $Row.Key -and -not $everyone) { 'Visible' } else { 'Collapsed' }
    $sorts = if ($everyone) { @('NoArtist', 'ArtistSort', 'Year', 'Album') } else { @('Year', 'Album') }
    if ((@($script:DiscoView.SortDescriptions | ForEach-Object PropertyName) -join ',') -ne ($sorts -join ',')) {
        $script:DiscoView.SortDescriptions.Clear()
        foreach ($p in $sorts) { $script:DiscoView.SortDescriptions.Add((New-Object ComponentModel.SortDescription $p, 'Ascending')) }
    }
    # The covers say who it's by on All artists, and the year on one artist.
    $ui.Disco.ItemContainerStyle = $script:Window.FindResource($(if ($everyone) { 'WallTile' } else { 'DiscoTile' }))
    $script:DiscoView.Refresh()
    if (-not $Row) { $ui.ArtName.Text = ''; $ui.ArtMeta.Text = ''; return }
    $cds = @($script:DiscoView)
    $ui.ArtName.Text = $Row.Name
    $genres = @($cds | ForEach-Object { ([string]$_.Genre) -split '\s*,\s*' } | Where-Object { $_ } | Group-Object | Sort-Object Count -Descending | Select-Object -First 4 | ForEach-Object Name)
    $labels = @($cds | ForEach-Object { $_.Label } | Where-Object { $_ } | Select-Object -Unique)
    $ui.ArtMeta.Text = (@($Row.Meta, ($genres -join ', '), $(if ($labels.Count) { "on $(@($labels | Select-Object -First 3) -join ', ')$(if ($labels.Count -gt 3) { ' and others' })" })) | Where-Object { $_ }) -join '  ·  '
    $sel = $ui.Grid.SelectedItem
    $inView = $sel -and $(if ($everyone) { $cds -contains $sel } else { (Get-ArtistKey $sel) -eq $Row.Key })
    if (-not $inView) { if ($cds.Count) { $ui.Grid.SelectedItem = $cds[0] } }
    else { $ui.Disco.SelectedItem = $sel; $ui.Disco.ScrollIntoView($sel) }
}


