# ---------------------------------------------------------------------------
#  Search: everything, or one field (the button in the search box), and
#  artist: album: year: label: genre: country: barcode: notes: typed in the box.
#  A year can be 1997, 1990-1999 (or 1990 to 1999) or 1990s. Everything typed has to match.
# ---------------------------------------------------------------------------
$script:SearchFields = [ordered]@{
    All     = @('All', 'Search your CDs')
    Artist  = @('Artist', 'Search by artist')
    Album   = @('Album', 'Search by album')
    Year    = @('Year', 'Year: 1997, 1990-1999 or 1990s')
    Label   = @('Label', 'Search by record label')
    Genre   = @('Genre', 'Search by genre')
    Barcode = @('Barcode', 'Search by barcode')
    Notes   = @('Notes', 'Search your notes')
    Shelf   = @('Kept', 'Search where CDs are kept')
    Track   = @('Track', 'Search for a song (track title)')
}
$script:SearchField = 'All'

function Get-SearchParts([string]$Text, [string]$Field) {
    <# The search as a list of { Field; Want }: each typed field:value, and the rest for the button's field. #>
    $parts = New-Object Collections.ArrayList
    $rx = '(?i)\b(artist|album|year|label|genre|country|barcode|notes?|source|from|shelf|kept|box|track|song)\s*:\s*("([^"]*)"?|\S*)'
    foreach ($m in [regex]::Matches($Text, $rx)) {
        $want = if ($m.Groups[3].Success) { $m.Groups[3].Value } else { $m.Groups[2].Value }
        $name = (Get-Culture).TextInfo.ToTitleCase($m.Groups[1].Value.ToLowerInvariant()) -replace '^Note$', 'Notes' -replace '^From$', 'Source' -replace '^(Kept|Box)$', 'Shelf' -replace '^Song$', 'Track'
        if ($want.Trim()) { [void]$parts.Add(@{ Field = $name; Want = $want.Trim() }) }
    }
    $rest = ([regex]::Replace($Text, $rx, ' ')).Trim()
    if ($rest) { [void]$parts.Add(@{ Field = $Field; Want = $rest }) }
    return , $parts
}

function Get-YearSpan([string]$Want) {
    <# 1997, 1990-1999 / 1990 to 1999, or 1990s as @(first, last); $null when it isn't a year. #>
    $Want = $Want.Trim()
    if ($Want -match '^(\d{4})\s*(?:-|to)\s*(\d{4})$') { $a = [int]$Matches[1]; $b = [int]$Matches[2]; if ($a -gt $b) { $a, $b = $b, $a }; return @($a, $b) }
    if ($Want -match "^(\d{3})0'?s$") { $a = [int]"$($Matches[1])0"; return @($a, ($a + 9)) }
    if ($Want -match '^\d{4}$') { return @([int]$Want, [int]$Want) }
    return $null
}

function Initialize-Search {
    <# Turns the search parts into what Test-CdSearch checks: the fields to look in, and any years. #>
    $script:SearchChecks = @(foreach ($c in $script:SearchParts) {
        $span = Get-YearSpan $c.Want
        $names = switch ($c.Field) {
            'All'  { @('Artist', 'Album', 'Label', 'Genre', 'Barcode', 'Notes', 'Shelf', 'TrackText') }
            'Track' { @('TrackText') }
            'Year' { if ($span) { @() } else { @('Year') } }
            default { @($c.Field) }
        }
        $mb = $null   # source: mb / musicbrainz, or hand / manual
        if ($c.Field -eq 'Source') { $names = @(); $span = $null; $mb = $c.Want -match '^(?i)m' }
        @{ Want = $c.Want; Names = $names; Span = $span; Country = ($c.Field -eq 'All'); Mb = $mb }
    })
}

function Test-CdSearch($Item) {
    foreach ($c in $script:SearchChecks) {
        $hit = $false
        foreach ($n in $c.Names) { if (([string]$Item.$n).IndexOf($c.Want, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $hit = $true; break } }
        if (-not $hit -and $c.Span) { $y = 0; if ([int]::TryParse($Item.Year, [ref]$y) -and $y -ge $c.Span[0] -and $y -le $c.Span[1]) { $hit = $true } }
        if (-not $hit -and $c.Country -and $Item.Country -eq $c.Want) { $hit = $true }
        if ($null -ne $c.Mb) { $hit = ($Item.FromMb -eq $c.Mb) }
        if (-not $hit) { return $false }
    }
    return $true
}

function Show-FieldMenu {
    $ui = $script:UI
    # A menu in the app's own look (the Windows one has a grey strip for icons).
    $menu = [Windows.Markup.XamlReader]::Parse((Expand-Xaml @'
<ContextMenu xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
             FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" HasDropShadow="False">
  <ContextMenu.Template><ControlTemplate TargetType="ContextMenu">
    <Border Background="{Card}" BorderBrush="{Thumb}" BorderThickness="1" CornerRadius="12" Padding="5"><StackPanel IsItemsHost="True"/></Border>
  </ControlTemplate></ContextMenu.Template>
  <ContextMenu.Resources>
    <Style TargetType="MenuItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="MenuItem">
        <Border x:Name="B" CornerRadius="8" Padding="14,6" MinWidth="120" Background="Transparent">
          <ContentPresenter ContentSource="Header" TextElement.Foreground="{Ink}"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsChecked" Value="True"><Setter TargetName="B" Property="Background" Value="{Select}"/></Trigger>
          <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="B" Property="Background" Value="{Hover}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </ContextMenu.Resources>
</ContextMenu>
'@))
    foreach ($k in $script:SearchFields.Keys) {
        $item = New-Object Windows.Controls.MenuItem
        $item.Header = if ($k -eq 'All') { 'Everything' } else { $k }
        $item.Tag = $k; $item.IsCheckable = $false; $item.IsChecked = ($k -eq $script:SearchField)
        $item.Foreground = Get-Brush 'Ink'
        $item.Add_Click({ Set-SearchField $this.Tag })
        [void]$menu.Items.Add($item)
    }
    $menu.PlacementTarget = $ui.BtnField; $menu.Placement = 'Bottom'; $menu.IsOpen = $true
}

function Set-SearchField([string]$Field) {
    $ui = $script:UI
    $script:SearchField = $Field
    $ui.BtnField.Content = $script:SearchFields[$Field][0]
    $ui.TxtHint.Text = $script:SearchFields[$Field][1]
    $ui.TxtSearch.Focus() | Out-Null
    Update-View
}

function Update-View {
    $q = $script:UI.TxtSearch.Text.Trim()
    $view = [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items)
    $script:SearchParts = Get-SearchParts $q $script:SearchField
    Initialize-Search
    $script:SearchTest = if ($script:SearchParts.Count) { { param($i) Test-CdSearch $i } } else { $null }
    $view.Filter = if ($script:SearchTest) { [Predicate[object]]$script:SearchTest } else { $null }
    $n = @($view).Count
    foreach ($k in @(@('KeyMb', 'source:mb'), @('KeyHand', 'source:hand'))) {
        $script:UI[$k[0]].Background = Get-Brush $(if ($q -eq $k[1]) { 'Select' } else { 'Chip' })
    }
    if ($script:SearchParts.Count) {
        $said = ($script:SearchParts | ForEach-Object { if ($_.Field -eq 'All') { '"{0}"' -f $_.Want } else { '{0} "{1}"' -f $_.Field.ToLowerInvariant(), $_.Want } }) -join ' and '
        Set-Status "$n CD$(if ($n -ne 1) { 's' }) match$(if ($n -eq 1) { 'es' }) $said."
    } else { Set-Status '' }
    if ($n -and -not $script:UI.Grid.SelectedItem) { $script:UI.Grid.SelectedItem = @($view)[0] }   # always a CD on the sleeve
    Update-Shelf
}

function Show-Details {
    $i = $script:UI.Grid.SelectedItem
    $ui = $script:UI
    $has = $i -is [CdItem]
    foreach ($b in 'BtnEdit', 'BtnRemove') { $ui[$b].IsEnabled = $has }
    $ui.BtnInfo.IsEnabled = $has -and ($i.Album -or $i.Artist)
    $ui.BtnVersions.IsEnabled = $has -and $i.Barcode
    # A barcode MusicBrainz didn't know can be added to MusicBrainz from here.
    $known = $has -and $i.Mbid -and $i.Mbid -ne '-'
    $canAdd = $has -and -not $known -and $i.Barcode
    $ui.BtnMb.Content = if ($canAdd) { 'Add to MusicBrainz' } else { 'MusicBrainz' }
    $ui.BtnMb.ToolTip = if ($canAdd) { "Open MusicBrainz's Add release page with this CD's details filled in, so the barcode is found next time" } else { 'Open its page on musicbrainz.org' }
    $ui.BtnMb.IsEnabled = $known -or $canAdd
    if (-not $has) {
        $ui.DCover.Background = $null; $ui.DDisc.Fill = Get-Brush 'Disc'; $ui.DNoCover.Text = 'Pick a CD'
        foreach ($t in 'DAlbum', 'DArtist', 'DMeta', 'DNotes') { $ui[$t].Text = '' }
        return
    }
    $pic = Get-Picture $i.Shown 600
    if ($pic) {
        $art = New-Object Windows.Media.ImageBrush $pic
        $art.Stretch = 'UniformToFill'
        $ui.DCover.Background = $art
    } else { $ui.DCover.Background = $null }
    # The CD's own label on the disc when the Cover Art Archive has a photo of it, else a plain blank CD.
    $label = if ($i.Disc -and $i.Disc -ne '-' -and $i.DiscOf -eq $i.Mbid) { Get-Picture $i.Disc 400 } else { $null }
    if ($label) { $lb = New-Object Windows.Media.ImageBrush $label; $lb.Stretch = 'UniformToFill'; $ui.DDisc.Fill = $lb }
    else { $ui.DDisc.Fill = Get-BlankDisc }
    # The drawing has its own hub and hole; a photo gets them drawn over it.
    $ui.DHub.Visibility = if ($label) { 'Visible' } else { 'Hidden' }
    $ui.DHole.Visibility = $ui.DHub.Visibility
    $ui.DDisc.ToolTip = if ($label) { "The CD's label, from the Cover Art Archive" } else { $null }
    $ui.DNoCover.Text = if ($pic) { '' } else { 'No cover. Edit to pick a picture, or look it up.' }
    $ui.DAlbum.Text = $i.Title
    $ui.DArtist.Text = $i.Artist
    $ui.DMeta.Text = (@($i.Year, $i.Label, $i.Country, $i.Genre,
        $(if ($i.Tracks) { "$($i.Tracks) track$(if ($i.Tracks -ne 1) { 's' })" }), $(if ($i.Discs -gt 1) { "$($i.Discs) discs" }),
        $(if ($i.Barcode) { "barcode $($i.Barcode)" }), $(if ($i.FromMb) { 'details from MusicBrainz' } else { 'entered by hand' }), $(if ($i.Shelf) { "kept: $($i.Shelf)" })) | Where-Object { $_ }) -join '  ·  '
    $ui.DNotes.Text = $i.Notes
}

# One background worker takes look-ups from a queue, so barcodes can be scanned one after another.
function New-LookupSync {
    return [hashtable]::Synchronized(@{ Items = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'
                                         Done = 0; Now = ''; Finished = $false; Cancel = $false; StopWhenEmpty = $false })
}
$script:Worker = $null
function Send-Lookup($Job) {
    if (-not $script:Worker -or $script:Worker.Sync.Finished) {
        if ($script:Worker) { try { $script:Worker.PS.EndInvoke($script:Worker.Handle) } catch { Write-AppLog "Look-up: $($_.Exception.Message)" }; $script:Worker.PS.Dispose() }
        $sync = New-LookupSync; $sync.StopWhenEmpty = $true
        $sync.Queue.Enqueue($Job)
        $ps = [PowerShell]::Create()
        [void]$ps.AddScript($script:LookupScan).AddArgument($sync).AddArgument($script:CoverDir).AddArgument($script:Agent)
        $script:Worker = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); Sync = $sync; Taken = 0; Sent = 1; Added = 0; Missing = 0; Filled = 0 }
    } else {
        $script:Worker.Sync.Queue.Enqueue($Job); $script:Worker.Sent++
    }
    $script:UI.Progress.Visibility = 'Visible'
}

# Checks a barcode before it's looked up or put on the Scan several list. Returns $true when it's fine.
function Test-NewBarcode([string]$Bc) {
    $ui = $script:UI
    if ($Bc.Length -lt 8 -or $Bc.Length -gt 14) { Set-Status "$Bc doesn't look like a CD barcode (they have 8 to 14 digits)." 'Warn'; return $false }
    $dup = @($script:Items | Where-Object { $_.Barcode -eq $Bc }) | Select-Object -First 1
    if ($dup) {
        $ui.Grid.SelectedItem = $dup; $ui.Grid.ScrollIntoView($dup)
        Set-Status "Already in your catalogue: $($dup.Artist) - $($dup.Title)." 'Warn'
        [Media.SystemSounds]::Exclamation.Play()
        return $false
    }
    if (@($script:Pending | Where-Object { $_ -eq $Bc }).Count) { Set-Status "$Bc is being looked up already."; return $false }
    return $true
}

function Send-Barcode([string]$Bc) {
    $script:Pending += $Bc
    Send-Lookup @{ Barcode = $Bc }
}

# Enter in the barcode box (or Add CD / Search). In Scan several, the barcode goes on the list
# instead, and Search (the button, Enter in an empty box, or typing "search") looks them all up.
function Add-Barcode {
    $ui = $script:UI
    $typed = $ui.TxtBarcode.Text.Trim()
    $bc = ($typed -replace '\D', '')
    $ui.TxtBarcode.Text = ''
    $ui.TxtBarcode.Focus() | Out-Null
    if ($script:Batching) {
        if ((-not $bc -and -not $typed) -or $typed -eq 'search') { Start-BatchSearch; return }
        if (-not $bc) { return }
        if (-not (Test-NewBarcode $bc)) { return }
        if ($script:Batch -contains $bc) { Set-Status "$bc is on the list already. Scan the next CD, or press Search." 'Warn'; [Media.SystemSounds]::Exclamation.Play(); return }
        $script:Batch += $bc
        Update-BatchUi
        Set-Status "$($script:Batch.Count) scanned, the last $bc. Scan the next CD, or press Search to look them all up."
        return
    }
    if (-not $bc) { return }
    if (-not (Test-NewBarcode $bc)) { return }
    Send-Barcode $bc
    Set-Status "Looking up $bc...$(if ($script:Pending.Count -gt 1) { " ($($script:Pending.Count) waiting)" })"
}
$script:Pending = @()
$script:Versions = @{}     # CD Id -> the versions MusicBrainz has for its barcode (this session only)
$script:ToChoose = @()     # CDs found with several versions, waiting for you to pick yours
$script:Choosing = $false

# Asks "Which version is yours?" for CDs found with several versions, one at a time, once the
# look-ups have finished (so scanning isn't interrupted) and no other window is open.
function Step-Choose {
    if ($script:Choosing -or $script:Batching -or $script:Worker -or -not $script:ToChoose.Count -or -not $script:Window.IsActive) { return }
    $id = $script:ToChoose[0]
    $script:ToChoose = @($script:ToChoose | Select-Object -Skip 1)
    $i = @($script:Items | Where-Object { $_.Id -eq $id }) | Select-Object -First 1
    if ($i) { Show-Versions $i }
}

