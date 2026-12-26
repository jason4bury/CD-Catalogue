# ---------------------------------------------------------------------------
#  More about this CD: the CD (track listing, release details, the album on
#  Wikipedia) and the artist (where from, formed or born, members, genres,
#  Wikipedia), side by side.
# ---------------------------------------------------------------------------
function Format-InfoDate([string]$Date) {
    try {
        if ($Date -match '^\d{4}-\d{2}-\d{2}$') { return ([datetime]::ParseExact($Date, 'yyyy-MM-dd', $null)).ToString('d MMMM yyyy') }
        if ($Date -match '^\d{4}-\d{2}$') { return ([datetime]::ParseExact($Date, 'yyyy-MM', $null)).ToString('MMMM yyyy') }
    } catch { Write-Verbose 'odd date' }
    return $Date
}

function Get-CountryName([string]$Code) {
    switch ($Code) { '' { return '' } 'XE' { return 'Europe' } 'XW' { return 'Worldwide' } 'XU' { return '' } }
    try { return (New-Object Globalization.RegionInfo $Code).DisplayName } catch { return $Code }   # not a country Windows knows: the code is shown
}

function Add-InfoText($Panel, [string]$Text, [string]$Kind = 'Body') {
    if (-not $Text) { return }
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Text; $t.TextWrapping = 'Wrap'
    switch ($Kind) {
        'Title' { $t.FontSize = 22; $t.FontWeight = 'SemiBold' }
        'Sub'   { $t.FontSize = 14; $t.Margin = '0,2,0,0' }
        'Head'  { $t.FontWeight = 'SemiBold'; $t.Foreground = Get-Brush 'Accent'; $t.Margin = '0,18,0,4' }
        'Soft'  { $t.Foreground = Get-Brush 'Soft'; $t.Margin = '0,4,0,0' }
        default { $t.Margin = '0,3,0,0'; $t.LineHeight = 19 }
    }
    [void]$Panel.Children.Add($t)
}

function Add-InfoFact($Panel, [string]$Label, [string]$Value) {
    if (-not $Value) { return }
    $d = New-Object Windows.Controls.DockPanel
    $d.Margin = '0,3,0,0'
    $l = New-Object Windows.Controls.TextBlock
    $l.Text = $Label; $l.Width = 100; $l.Foreground = Get-Brush 'Soft'
    [Windows.Controls.DockPanel]::SetDock($l, 'Left')
    $v = New-Object Windows.Controls.TextBlock
    $v.Text = $Value; $v.TextWrapping = 'Wrap'
    [void]$d.Children.Add($l); [void]$d.Children.Add($v)
    [void]$Panel.Children.Add($d)
}

function Add-InfoLinks($Panel, [array]$Links) {
    $Links = @($Links | Where-Object { $_[1] })
    if (-not $Links.Count) { return }
    $t = New-Object Windows.Controls.TextBlock
    $t.Margin = '0,16,0,0'; $t.TextWrapping = 'Wrap'
    $first = $true
    foreach ($l in $Links) {
        if (-not $first) { $t.Inlines.Add((New-Object Windows.Documents.Run '     ')) }
        $first = $false
        $h = New-Object Windows.Documents.Hyperlink (New-Object Windows.Documents.Run $l[0])
        $h.Foreground = Get-Brush 'Accent'; $h.Tag = $l[1]; $h.ToolTip = $l[1]
        $h.Add_Click({ try { Start-Process $this.Tag } catch { Write-AppLog "Link: $($_.Exception.Message)" } })
        $t.Inlines.Add($h)
    }
    [void]$Panel.Children.Add($t)
}

function Show-InfoResult($Win, [CdItem]$Item, $Res) {
    $p = $Win.FindName('ICd'); $p.Children.Clear()
    $cd = $Res.Cd
    $top = New-Object Windows.Controls.DockPanel
    $pic = Get-Picture $Item.Shown 220
    if ($pic) {
        $img = New-Object Windows.Controls.Image
        $img.Width = 110; $img.Height = 110; $img.Margin = '0,0,14,0'; $img.VerticalAlignment = 'Top'; $img.Source = $pic
        [Windows.Controls.DockPanel]::SetDock($img, 'Left'); [void]$top.Children.Add($img)
    }
    # The disc beside the cover: the CD's own label when there's a photo of it, else a blank CD.
    $disc = New-Object Windows.Controls.Grid
    $disc.Width = 110; $disc.Height = 110; $disc.Margin = '0,0,16,0'; $disc.VerticalAlignment = 'Top'
    $label = if ($Item.Disc -and $Item.Disc -ne '-' -and $Item.DiscOf -eq $Item.Mbid) { Get-Picture $Item.Disc 220 } else { $null }
    $face = New-Object Windows.Shapes.Ellipse
    if ($label) { $lb = New-Object Windows.Media.ImageBrush $label; $lb.Stretch = 'UniformToFill'; $face.Fill = $lb } else { $face.Fill = Get-BlankDisc }
    [void]$disc.Children.Add($face)
    if ($label) {
        foreach ($h in @(@(32, 0.65), @(13, 1.0))) {
            $e = New-Object Windows.Shapes.Ellipse; $e.Width = $h[0]; $e.Height = $h[0]; $e.Fill = Get-Brush 'Card'; $e.Opacity = $h[1]
            [void]$disc.Children.Add($e)
        }
        $disc.ToolTip = "The CD's label, from the Cover Art Archive"
    } else { $disc.ToolTip = 'No photo of this CD''s label yet' }
    [Windows.Controls.DockPanel]::SetDock($disc, 'Left'); [void]$top.Children.Add($disc)
    $tp = New-Object Windows.Controls.StackPanel; $tp.VerticalAlignment = 'Center'; [void]$top.Children.Add($tp)
    [void]$p.Children.Add($top)
    Add-InfoText $tp $(if ($cd) { $cd.Title } else { $Item.Title }) 'Title'
    Add-InfoText $tp $(if ($cd) { $cd.Artist } else { $Item.Artist }) 'Sub'
    if ($cd) { Add-InfoText $tp $cd.Disambiguation 'Soft' }
    Add-InfoText $p 'THE CD' 'Head'
    if ($cd) {
        Add-InfoFact $p 'Type' $cd.Type
        Add-InfoFact $p 'First out' (Format-InfoDate $cd.First)
        Add-InfoFact $p 'This pressing' ((@((Format-InfoDate $cd.Date), (Get-CountryName $cd.Country)) | Where-Object { $_ }) -join ', ')
        Add-InfoFact $p 'Label' (@($cd.Labels) -join '; ')
        Add-InfoFact $p 'Format' ((@($cd.Format, $cd.Packaging) | Where-Object { $_ -and $_ -ne 'None' }) -join ', ')
        Add-InfoFact $p 'Barcode' $cd.Barcode
        Add-InfoFact $p 'Genres' ((Get-Culture).TextInfo.ToTitleCase((@($cd.Genres) -join ', ')))
        if ($cd.Wiki.Text) { Add-InfoText $p 'ABOUT THE ALBUM' 'Head'; Add-InfoText $p $cd.Wiki.Text }
        foreach ($disc in @($cd.Discs)) {
            $n = @($disc.Tracks).Count
            Add-InfoText $p $(if ($disc.Name) { "$(([string]$disc.Name).ToUpper())  ·  $n TRACKS" } else { "TRACKS  ·  $n" }) 'Head'
            foreach ($tr in @($disc.Tracks)) {
                $d = New-Object Windows.Controls.DockPanel
                $d.Margin = '0,2,0,0'
                $no = New-Object Windows.Controls.TextBlock; $no.Text = $tr.No; $no.Width = 30; $no.Foreground = Get-Brush 'Soft'
                $len = New-Object Windows.Controls.TextBlock; $len.Text = $tr.Length; $len.Foreground = Get-Brush 'Soft'; $len.Margin = '10,0,0,0'
                [Windows.Controls.DockPanel]::SetDock($no, 'Left'); [Windows.Controls.DockPanel]::SetDock($len, 'Right')
                $ti = New-Object Windows.Controls.TextBlock; $ti.TextWrapping = 'Wrap'
                $ti.Text = [string]$tr.Title + $(if ($tr.Artist -and $cd.Artist -and $tr.Artist -ne $cd.Artist) { "  ($($tr.Artist))" })
                [void]$d.Children.Add($no); [void]$d.Children.Add($len); [void]$d.Children.Add($ti)
                [void]$p.Children.Add($d)
            }
        }
        Add-InfoLinks $p @(@('MusicBrainz', $cd.Url), @('Wikipedia', $cd.Wiki.Url), @('Discogs', $cd.Discogs))
    } else {
        Add-InfoFact $p 'Year' $Item.Year
        Add-InfoFact $p 'Label' $Item.Label
        Add-InfoFact $p 'Barcode' $Item.Barcode
        Add-InfoText $p "This CD isn't linked to MusicBrainz, so there's no track listing. Edit and Look up links it." 'Soft'
    }

    $p = $Win.FindName('IArtist'); $p.Children.Clear()
    $a = $Res.Artist
    if (-not $a) {
        Add-InfoText $p $(if ($Item.Artist) { $Item.Artist } else { 'The artist' }) 'Title'
        Add-InfoText $p $(if ($Item.Artist -match '^various') { 'A compilation by various artists.' } else { "This artist wasn't found in MusicBrainz." }) 'Soft'
        return
    }
    Add-InfoText $p $a.Name 'Title'
    Add-InfoText $p ((@($a.Type, $a.Disambiguation) | Where-Object { $_ }) -join '  ·  ') 'Soft'
    Add-InfoText $p 'THE ARTIST' 'Head'
    Add-InfoFact $p 'From' ((@($a.From, $a.Country) | Where-Object { $_ } | Select-Object -Unique) -join ', ')
    $isGroup = $a.Type -match 'Group|Orchestra|Choir'
    $isPerson = $a.Type -eq 'Person'
    Add-InfoFact $p $(if ($isGroup) { 'Formed' } elseif ($isPerson) { 'Born' } else { 'Started' }) (Format-InfoDate $a.Begin)
    if ($a.Ended) { Add-InfoFact $p $(if ($isGroup) { 'Split up' } elseif ($isPerson) { 'Died' } else { 'Ended' }) $(if ($a.End) { Format-InfoDate $a.End } else { 'Yes' }) }
    Add-InfoFact $p 'Genres' ((Get-Culture).TextInfo.ToTitleCase((@($a.Genres) -join ', ')))
    if ($a.Wiki.Text) { Add-InfoText $p 'ABOUT THE ARTIST' 'Head'; Add-InfoText $p $a.Wiki.Text }
    if (@($a.Members).Count) { Add-InfoText $p 'MEMBERS' 'Head'; foreach ($m in @($a.Members)) { Add-InfoText $p $m } }
    if (@($a.MemberOf).Count) { Add-InfoText $p 'MEMBER OF' 'Head'; foreach ($m in @($a.MemberOf)) { Add-InfoText $p $m } }
    Add-InfoLinks $p @(@('MusicBrainz', $a.Url), @('Wikipedia', $a.Wiki.Url), @('Official site', $a.Home), @('Discogs', $a.Discogs))
}

function Show-Info([CdItem]$Item) {
    if (-not $Item) { return }
    $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="1000" Height="700" MinWidth="720" MinHeight="420" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Page}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <DockPanel Margin="18,8,18,14">
    <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
      <StackPanel Orientation="Horizontal" DockPanel.Dock="Right">
        <Button x:Name="IRefresh" Content="Look up again" ToolTip="Get the latest from MusicBrainz and Wikipedia"/>
        <Button x:Name="IClose" Content="Close" Style="{StaticResource Accent}" MinWidth="80" Margin="0" IsCancel="True"/>
      </StackPanel>
      <TextBlock x:Name="IStatus" Foreground="{Soft}" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,12,0"/>
    </DockPanel>
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/></Grid.ColumnDefinitions>
      <Border Background="{Card}" CornerRadius="22">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Padding="22,18,14,18"><StackPanel x:Name="ICd"/></ScrollViewer>
      </Border>
      <Border Grid.Column="2" Background="{Card}" CornerRadius="22">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Padding="22,18,14,18"><StackPanel x:Name="IArtist"/></ScrollViewer>
      </Border>
    </Grid>
  </DockPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
    $w = New-XamlWindow $x $script:Window
    $w.Title = "More about $($Item.Artist) - $($Item.Title)"
    $status = $w.FindName('IStatus')
    $infoDir = Join-Path $script:DataDir 'Info'
    $key = if ($Item.Mbid -and $Item.Mbid -ne '-') { $Item.Mbid } else { 'artist-' + (($Item.Artist -replace '[^\w]', '_').ToLower()) }
    $cache = Join-Path $infoDir "$key.json"
    $st = @{ Sync = $null; PS = $null; Handle = $null }
    $timer = New-Object Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(200)
    $start = {
        $w.FindName('IRefresh').IsEnabled = $false
        foreach ($n in 'ICd', 'IArtist') { $w.FindName($n).Children.Clear() }
        Add-InfoText $w.FindName('ICd') 'Looking it up...' 'Soft'
        $sync = [hashtable]::Synchronized(@{ Now = 'Starting...'; Finished = $false; Result = $null; Error = '' })
        $ps = [PowerShell]::Create()
        [void]$ps.AddScript($script:InfoScan).AddArgument($sync).AddArgument([string]$Item.Mbid).AddArgument([string]$Item.Artist).AddArgument($script:Agent).AddArgument((Get-Culture).TwoLetterISOLanguageName)
        $st.Sync = $sync; $st.PS = $ps; $st.Handle = $ps.BeginInvoke()
        $timer.Start()
    }
    $timer.Add_Tick({
        $s = $st.Sync
        if (-not $s.Finished) { $status.Text = $s.Now; return }
        $timer.Stop()
        try { $st.PS.EndInvoke($st.Handle) } catch { Write-AppLog "Info: $($_.Exception.Message)" }
        $st.PS.Dispose(); $st.PS = $null
        $w.FindName('IRefresh').IsEnabled = $true
        if (-not $s.Result) {
            $status.Text = "Couldn't look it up: $($s.Error)"; Write-AppLog "Info for $($Item.Artist) - $($Item.Title): $($s.Error)"
            $w.FindName('ICd').Children.Clear(); Add-InfoText $w.FindName('ICd') "Couldn't reach MusicBrainz. Check the internet connection and press Look up again." 'Soft'
            return
        }
        $res = $s.Result
        try {
            if (-not (Test-Path -LiteralPath $infoDir)) { New-Item -ItemType Directory -Path $infoDir -Force | Out-Null }
            $res | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $cache -Encoding UTF8
            $res = Get-Content -LiteralPath $cache -Raw -Encoding UTF8 | ConvertFrom-Json   # the same shape as when it's read back next time
        } catch { Write-AppLog "Info cache: $($_.Exception.Message)" }
        Invoke-Safely { Show-InfoResult $w $Item $res }
        $status.Text = 'From MusicBrainz and Wikipedia.'
        Write-AppLog "Info looked up for $($Item.Artist) - $($Item.Title)"
        # A CD with no genre gets one from MusicBrainz.
        $g = @(@($res.Cd.Genres) | Where-Object { $_ } | Select-Object -First 2)
        if (-not $Item.Genre -and $g.Count) {
            $Item.Genre = (Get-Culture).TextInfo.ToTitleCase(($g -join ', '))
            Save-Catalogue; [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items).Refresh(); Show-Details
        }
    })
    $w.FindName('IRefresh').Add_Click({ & $start })
    $w.FindName('IClose').Add_Click({ $w.Close() })
    $w.Add_Closing({ $timer.Stop(); if ($st.PS) { try { $st.PS.Stop(); $st.PS.Dispose() } catch { Write-Verbose 'stopped' } } })
    $w.Add_ContentRendered({
        $res = $null
        if (Test-Path -LiteralPath $cache) { try { $res = Get-Content -LiteralPath $cache -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $res = $null <# a damaged saved copy: looked up again #> } }
        if ($res) {
            Invoke-Safely { Show-InfoResult $w $Item $res }
            $when = try { ([datetime]$res.Fetched).ToString('d MMMM yyyy') } catch { '' }   # no look-up date: none shown
            $status.Text = "From MusicBrainz and Wikipedia$(if ($when) { ", looked up $when" }). Look up again for the latest."
        } else { & $start }
    })
    [void]$w.ShowDialog()
}

