# ---------------------------------------------------------------------------
#  What's missing? An artist's albums on MusicBrainz, and which of them you have.
# ---------------------------------------------------------------------------
$script:GapScan = {
    param([string[]]$Mbids, [string]$Agent)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    function Get-Mb([string]$Path) {
        for ($try = 0; $try -lt 3; $try++) {
            Start-Sleep -Milliseconds (1100 + 2000 * $try)
            try { return Invoke-RestMethod -Uri "https://musicbrainz.org/ws/2/$Path" -UserAgent $Agent -TimeoutSec 20 }
            catch {
                $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }   # no web status: not a web error
                if ($try -eq 2 -or $code -eq 400 -or $code -eq 404) { throw }   # only "busy" is worth asking again
            }
        }
    }
    try {
        Start-Sleep -Milliseconds 1500   # let a background track or disc look-up finish first
        $owned = @{}; $artist = $null
        foreach ($m in @($Mbids | Select-Object -First 40)) {
            # Each of your CDs: which album it is (and, from the first that answers, who the artist is).
            try { $x = Get-Mb "release/$($m)?inc=artist-credits+release-groups&fmt=json" } catch { continue }   # a CD MusicBrainz no longer has
            if ($x.'release-group'.id) { $owned[[string]$x.'release-group'.id] = $true }
            if (-not $artist) { $artist = @($x.'artist-credit')[0].artist }
        }
        if (-not $artist) { throw "MusicBrainz didn't answer for any of these CDs" }
        $all = @(); $offset = 0
        do {
            $page = Get-Mb "release-group?artist=$($artist.id)&type=album&limit=100&offset=$offset&fmt=json"
            $all += @($page.'release-groups'); $offset += 100
        } while ($offset -lt [int]$page.'release-group-count' -and $offset -lt 500)
        $albums = @($all | Where-Object { $_.'primary-type' -eq 'Album' -and -not @($_.'secondary-types').Count } | ForEach-Object {
            @{ Id = [string]$_.id; Title = [string]$_.title; Date = [string]$_.'first-release-date'; Have = $owned.ContainsKey([string]$_.id) } })
        return @{ Artist = [string]$artist.name; ArtistId = [string]$artist.id; Albums = $albums }
    } catch { return @{ Error = $_.Exception.Message } }
}

function Show-Gaps {
    <# The selected artist's studio albums on MusicBrainz, with the ones you have marked. #>
    $row = $script:UI.ArtistList.SelectedItem
    if (-not $row -or -not $row.Key -or $row.Key -eq '*') { return }
    $mine = @($script:Items | Where-Object { (Get-ArtistKey $_) -eq $row.Key })
    $ids = @($mine | Where-Object { $_.FromMb } | ForEach-Object { $_.Mbid } | Select-Object -Unique)
    if (-not $ids.Count) { [void](Show-AppMessage "None of your $($row.Name) CDs came from MusicBrainz, so their albums can't be looked up. Look one up (Edit, then Look up) and try again."); return }
    $norm = { param($t) ([string]$t).ToLowerInvariant() -replace '[^\p{L}\p{N}]', '' }
    $titles = @($mine | ForEach-Object { & $norm $_.Album })
    $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="640" Height="620" MinWidth="460" MinHeight="360" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Card}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <DockPanel Margin="22,6,22,18">
    <TextBlock x:Name="GIntro" DockPanel.Dock="Top" TextWrapping="Wrap" LineHeight="20" Margin="0,0,0,12" Text="Looking at MusicBrainz... this takes a second or two for each of your CDs by them."/>
    <DockPanel DockPanel.Dock="Bottom" Margin="0,14,0,0">
      <Button x:Name="GClose" Content="Close" DockPanel.Dock="Right" MinWidth="80" Margin="0" IsCancel="True" IsDefault="True"/>
      <TextBlock Foreground="{Soft}" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,12,0"
                 Text="Studio albums only (no singles, live albums or compilations), as MusicBrainz lists them."/>
    </DockPanel>
    <ProgressBar x:Name="GWait" DockPanel.Dock="Top" Height="3" IsIndeterminate="True" Margin="0,0,0,10"/>
    <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="GList"/></ScrollViewer>
  </DockPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
    $w = New-XamlWindow $x $script:Window
    $w.Title = "What's missing? $($row.Name)"
    $script:GapsOpen = $true   # background look-ups wait, so MusicBrainz isn't asked twice a second
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($script:GapScan).AddArgument([string[]]$ids).AddArgument($script:Agent)
    $st = @{ PS = $ps; Handle = $ps.BeginInvoke(); Done = $false }
    $tick = New-Object Windows.Threading.DispatcherTimer
    $tick.Interval = [TimeSpan]::FromMilliseconds(300)
    $tick.Add_Tick({
        if ($st.Done -or -not $st.Handle.IsCompleted) { return }
        $st.Done = $true; $tick.Stop()
        $res = $null; try { $res = @($st.PS.EndInvoke($st.Handle)) | Select-Object -Last 1 } catch { $res = @{ Error = $_.Exception.Message } }
        $st.PS.Dispose()
        $w.FindName('GWait').Visibility = 'Collapsed'
        $intro = $w.FindName('GIntro'); $list = $w.FindName('GList')
        if (-not $res -or $res.Error) { $intro.Text = "Couldn't ask MusicBrainz just now$(if ($res.Error) { " ($($res.Error))" }). Try again in a minute."; return }
        $albums = @($res.Albums | ForEach-Object { if (-not $_.Have -and $titles -contains (& $norm $_.Title)) { $_.Have = $true }; $_ } | Sort-Object { if ($_.Date) { $_.Date } else { '9999' } })
        $have = @($albums | Where-Object { $_.Have }).Count
        $intro.Text = if ($albums.Count) { "MusicBrainz lists $($albums.Count) studio album$(if ($albums.Count -ne 1) { 's' }) by $($res.Artist). You have $have of them, so $($albums.Count - $have) $(if ($albums.Count - $have -eq 1) { 'is' } else { 'are' }) missing." } else { "MusicBrainz doesn't list any studio albums by $($res.Artist)." }
        foreach ($a in $albums) {
            $g = New-Object Windows.Controls.Grid; $g.Margin = '0,3'
            foreach ($cw in '56', '*', 'Auto', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($cw); $g.ColumnDefinitions.Add($cd) }
            $yr = New-Object Windows.Controls.TextBlock; $yr.Text = if ($a.Date) { $a.Date.Substring(0, [Math]::Min(4, $a.Date.Length)) } else { '' }; $yr.Foreground = Get-Brush 'Soft'; $yr.VerticalAlignment = 'Center'
            $tt = New-Object Windows.Controls.TextBlock; $tt.Text = $a.Title; $tt.TextTrimming = 'CharacterEllipsis'; $tt.VerticalAlignment = 'Center'; $tt.ToolTip = $a.Title
            if ($a.Have) { $tt.FontWeight = 'SemiBold' }
            $chip = New-Object Windows.Controls.Border; $chip.CornerRadius = 8; $chip.Padding = '8,1,8,2'; $chip.Margin = '10,0'; $chip.VerticalAlignment = 'Center'
            $ct = New-Object Windows.Controls.TextBlock; $ct.FontSize = 11.5; $ct.FontWeight = 'SemiBold'; $chip.Child = $ct
            if ($a.Have) { $chip.Background = Get-Brush 'Accent'; $ct.Foreground = Get-Brush 'AccentInk'; $ct.Text = 'You have it' }
            else { $chip.Background = Get-Brush 'Chip'; $ct.Foreground = Get-Brush 'Soft'; $ct.Text = 'Missing' }
            $pg = New-Object Windows.Controls.Button; $pg.Content = 'See on MusicBrainz'; $pg.Padding = '12,5'; $pg.Margin = '0'; $pg.Tag = $a.Id
            $pg.Add_Click({ Start-Process "https://musicbrainz.org/release-group/$($this.Tag)" })
            [Windows.Controls.Grid]::SetColumn($tt, 1); [Windows.Controls.Grid]::SetColumn($chip, 2); [Windows.Controls.Grid]::SetColumn($pg, 3)
            foreach ($c in $yr, $tt, $chip, $pg) { [void]$g.Children.Add($c) }
            [void]$list.Children.Add($g)
        }
    })
    $tick.Start()
    $w.FindName('GClose').Add_Click({ $w.Close() })
    $w.Add_Closed({ $script:GapsOpen = $false; $tick.Stop(); if (-not $st.Done) { try { $st.PS.Stop() } catch { Write-Verbose 'stopped' }; $st.PS.Dispose() } })
    [void]$w.ShowDialog()
}

