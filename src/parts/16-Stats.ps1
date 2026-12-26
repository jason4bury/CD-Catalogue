# ---------------------------------------------------------------------------
#  Stats: the collection in numbers
# ---------------------------------------------------------------------------
function Show-Stats {
    $all = @($script:Items)
    if (-not $all.Count) { [void](Show-AppMessage 'There are no CDs yet, so there are no stats.'); return }
    $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="780" Height="640" MinWidth="560" MinHeight="400" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Page}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <DockPanel Margin="20,6,20,18">
    <Button x:Name="SClose" DockPanel.Dock="Bottom" Content="Close" HorizontalAlignment="Right" MinWidth="80" Margin="0,14,0,0" IsCancel="True" IsDefault="True"/>
    <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="SBody"/></ScrollViewer>
  </DockPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
    $w = New-XamlWindow $x $script:Window
    $w.Title = 'Your collection in numbers'
    $body = $w.FindName('SBody')
    $card = {
        param([string]$Title)
        $bd = New-Object Windows.Controls.Border
        $bd.Background = Get-Brush 'Card'; $bd.CornerRadius = 18; $bd.Padding = '18,14'; $bd.Margin = '0,0,0,12'
        $sp = New-Object Windows.Controls.StackPanel; $bd.Child = $sp
        $t = New-Object Windows.Controls.TextBlock; $t.Text = $Title.ToUpper(); $t.Foreground = Get-Brush 'Accent'; $t.FontWeight = 'SemiBold'; $t.Margin = '0,0,0,8'
        [void]$sp.Children.Add($t); [void]$body.Children.Add($bd)
        return $sp
    }
    $bars = {
        param($Panel, $Pairs)   # @(@(label, count), ...)
        $max = [Math]::Max(1, (@($Pairs | ForEach-Object { $_[1] }) | Measure-Object -Maximum).Maximum)
        foreach ($p in $Pairs) {
            $g = New-Object Windows.Controls.Grid; $g.Margin = '0,2'
            foreach ($cw in '170', '*', '44') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($cw); $g.ColumnDefinitions.Add($cd) }
            $l = New-Object Windows.Controls.TextBlock; $l.Text = $p[0]; $l.TextTrimming = 'CharacterEllipsis'; $l.VerticalAlignment = 'Center'; $l.ToolTip = $p[0]
            $bar = New-Object Windows.Controls.Border; $bar.Height = 14; $bar.CornerRadius = 7; $bar.Background = Get-Brush 'Accent'; $bar.HorizontalAlignment = 'Left'
            $bar.Width = [Math]::Max(6, 360.0 * $p[1] / $max); $bar.Margin = '8,0'
            $n = New-Object Windows.Controls.TextBlock; $n.Text = [string]$p[1]; $n.Foreground = Get-Brush 'Soft'; $n.HorizontalAlignment = 'Right'; $n.VerticalAlignment = 'Center'
            [Windows.Controls.Grid]::SetColumn($bar, 1); [Windows.Controls.Grid]::SetColumn($n, 2)
            foreach ($c in $l, $bar, $n) { [void]$g.Children.Add($c) }
            [void]$Panel.Children.Add($g)
        }
    }
    $top = {
        param($Values, [int]$Count = 10)
        @($Values | Where-Object { $_ } | Group-Object | Sort-Object @{ Expression = 'Count'; Descending = $true }, Name | Select-Object -First $Count | ForEach-Object { , @($_.Name, $_.Count) })
    }
    # The numbers
    $artists = @($all | Where-Object { ([string]$_.Artist).Trim() } | ForEach-Object { ([string]$_.Artist).Trim().ToLowerInvariant() } | Select-Object -Unique).Count
    $tracks = ($all | Measure-Object Tracks -Sum).Sum
    $discs = (@($all | ForEach-Object { [Math]::Max(1, [int]$_.Discs) }) | Measure-Object -Sum).Sum
    $mb = @($all | Where-Object { $_.FromMb }).Count
    $years = @($all | Where-Object { $_.Year -match '^\d{4}$' } | ForEach-Object { [int]$_.Year } | Sort-Object)
    $sp = & $card 'Your collection'
    $facts = [ordered]@{
        'CDs' = $all.Count; 'Artists' = $artists; 'Discs' = $discs; 'Tracks' = $tracks
        'Years' = $(if ($years.Count) { "$($years[0]) to $($years[-1])" } else { '' })
        'With a cover' = @($all | Where-Object { $_.Shown }).Count
        'Details from MusicBrainz' = $mb; 'Entered by hand' = $all.Count - $mb
        'With a place kept' = @($all | Where-Object { $_.Shelf }).Count
    }
    foreach ($k in $facts.Keys) {
        if ("$($facts[$k])" -eq '') { continue }
        $g = New-Object Windows.Controls.Grid; $g.Margin = '0,2'
        foreach ($cw in '200', '*') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($cw); $g.ColumnDefinitions.Add($cd) }
        $l = New-Object Windows.Controls.TextBlock; $l.Text = $k; $l.Foreground = Get-Brush 'Soft'
        $v = New-Object Windows.Controls.TextBlock; $v.Text = [string]$facts[$k]; $v.FontWeight = 'SemiBold'
        [Windows.Controls.Grid]::SetColumn($v, 1); [void]$g.Children.Add($l); [void]$g.Children.Add($v); [void]$sp.Children.Add($g)
    }
    # Decades
    if ($years.Count) {
        $sp = & $card 'By decade'
        & $bars $sp @($years | ForEach-Object { [int]([Math]::Floor($_ / 10) * 10) } | Group-Object | Sort-Object { [int]$_.Name } | ForEach-Object { , @("$($_.Name)s", $_.Count) })
    }
    $names = @{}; foreach ($i in $all) { $k = ([string]$i.Artist).Trim(); if ($k -and -not $names.ContainsKey($k.ToLowerInvariant())) { $names[$k.ToLowerInvariant()] = $k } }
    $a = & $top @($all | ForEach-Object { ([string]$_.Artist).Trim().ToLowerInvariant() } | Where-Object { $_ })
    if ($a.Count) { $sp = & $card 'Artists you have most of'; & $bars $sp @($a | ForEach-Object { , @($names[$_[0]], $_[1]) }) }
    $l = & $top @($all | ForEach-Object { ([string]$_.Label).Trim() })
    if ($l.Count) { $sp = & $card 'Top labels'; & $bars $sp $l }
    $gs = & $top @($all | ForEach-Object { ([string]$_.Genre) -split '\s*,\s*' } | ForEach-Object { (Get-Culture).TextInfo.ToTitleCase($_.Trim().ToLowerInvariant()) })
    if ($gs.Count) { $sp = & $card 'Top genres'; & $bars $sp $gs }
    $sh = & $top @($all | ForEach-Object { ([string]$_.Shelf).Trim() }) 20
    if ($sh.Count) { $sp = & $card 'Where they are kept'; & $bars $sp $sh }
    $w.FindName('SClose').Add_Click({ $w.Close() })
    [void]$w.ShowDialog()
}

