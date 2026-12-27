# ---------------------------------------------------------------------------
#  Which version is yours? MusicBrainz often has several releases (pressings,
#  countries, reissues, box sets) with the same barcode.
# ---------------------------------------------------------------------------
function Show-Versions([CdItem]$Item) {
    $script:Choosing = $true
    try {
        $vers = $script:Versions[$Item.Id]
        if (-not $vers) {
            if (-not $Item.Barcode) { return }
            Set-Status "Getting the versions of $($Item.Barcode) from MusicBrainz..."
            $script:Window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Render)
            $sync = New-LookupSync; $sync.StopWhenEmpty = $true; $sync.Queue.Enqueue(@{ Barcode = $Item.Barcode; ListOnly = $true })
            & $script:LookupScan $sync $script:CoverDir $script:Agent
            $r = @($sync.Items)[0]
            if (-not $r -or $r.Failed) { Set-Status "Couldn't get the versions just now (MusicBrainz is busy). Try again in a moment." 'Warn'; return }
            $vers = @($r.Versions)
            if (-not $vers.Count) { Set-Status "MusicBrainz has no version with barcode $($Item.Barcode)." 'Warn'; return }
            $script:Versions[$Item.Id] = $vers
            Set-Status "MusicBrainz has $($vers.Count) version$(if ($vers.Count -ne 1) { 's' }) of $($Item.Barcode)."
        }
        $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="720" Height="600" MinWidth="520" MinHeight="360" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Card}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <DockPanel Margin="22,8,22,18">
    <TextBlock x:Name="VIntro" DockPanel.Dock="Top" TextWrapping="Wrap" LineHeight="20" Margin="0,0,0,12"/>
    <DockPanel DockPanel.Dock="Bottom" Margin="0,14,0,0">
      <TextBlock DockPanel.Dock="Left" Foreground="{Soft}" VerticalAlignment="Center" TextWrapping="Wrap" MaxWidth="440"
                 Text="Check the label, catalogue number and country printed on your CD's back or spine."/>
      <Button x:Name="VKeep" Content="Keep the current one" HorizontalAlignment="Right" Margin="0" IsCancel="True"/>
    </DockPanel>
    <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="VList"/></ScrollViewer>
  </DockPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
        $w = New-XamlWindow $x $script:Window
        $w.Title = 'Which version is yours?'
        $w.FindName('VIntro').Text = "MusicBrainz has $($vers.Count) version$(if ($vers.Count -ne 1) { 's' }) with barcode $($Item.Barcode). Pick the one you have: its details and cover are used for $($Item.Artist) - $($Item.Title)."
        $list = $w.FindName('VList')
        $pickedRef = @{ Id = $null }
        foreach ($v in $vers) {
            $row = New-Object Windows.Controls.Grid
            $row.Margin = '0,0,0,8'
            foreach ($cw in 'Auto', '*', 'Auto') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($cw); $row.ColumnDefinitions.Add($cd) }
            $cur = $Item.Mbid -eq $v.Id
            $b = New-Object Windows.Controls.Button
            if ($cur) { $b.Style = $w.FindResource('Accent') }
            $b.HorizontalContentAlignment = 'Stretch'; $b.Padding = '10,8'; $b.Margin = '0'; $b.Tag = $v.Id
            $b.ToolTip = if ($cur) { 'The version you have now' } else { 'Use this version' }
            [Windows.Controls.Grid]::SetColumnSpan($b, 2)
            $inner = New-Object Windows.Controls.DockPanel
            $pic = New-Object Windows.Controls.Border
            $pic.Width = 72; $pic.Height = 72; $pic.CornerRadius = 8; $pic.Margin = '0,0,12,0'; $pic.Background = Get-Brush 'Sleeve'
            try {
                $img = New-Object Windows.Media.Imaging.BitmapImage
                $img.BeginInit(); $img.UriSource = [uri]"https://coverartarchive.org/release/$($v.Id)/front-250"; $img.DecodePixelWidth = 144; $img.EndInit()
                $ib = New-Object Windows.Media.ImageBrush $img; $ib.Stretch = 'UniformToFill'
                $pic.Background = $ib
            } catch { Write-Verbose 'no cover' }
            [Windows.Controls.DockPanel]::SetDock($pic, 'Left'); [void]$inner.Children.Add($pic)
            $txt = New-Object Windows.Controls.StackPanel
            $txt.VerticalAlignment = 'Center'
            $t1 = New-Object Windows.Controls.TextBlock
            $t1.Text = "$($v.Title)$(if ($v.Artist) { "  -  $($v.Artist)" })$(if ($cur) { '   (current)' })"; $t1.FontWeight = 'SemiBold'; $t1.TextTrimming = 'CharacterEllipsis'
            $t2 = New-Object Windows.Controls.TextBlock
            $t2.Text = (@($v.Date, $(if ($v.Country) { Get-CountryName $v.Country }), $v.Label, $(if ($v.CatNo) { "cat. $($v.CatNo)" })) | Where-Object { $_ }) -join '  ·  '
            $t2.TextWrapping = 'Wrap'; $t2.Margin = '0,3,0,0'
            $t3 = New-Object Windows.Controls.TextBlock
            $t3.Text = (@($v.Format, $(if ($v.Tracks) { "$($v.Tracks) tracks" }), $v.Packaging, $(if ($v.Status -and $v.Status -ne 'Official') { $v.Status }), $v.Note) | Where-Object { $_ }) -join '  ·  '
            $t3.TextWrapping = 'Wrap'; $t3.Margin = '0,2,0,0'; $t3.Opacity = 0.75
            foreach ($tb in $t1, $t2, $t3) { [void]$txt.Children.Add($tb) }
            [void]$inner.Children.Add($txt)
            $b.Content = $inner
            $b.Add_Click({ $pickedRef.Id = [string]$this.Tag; [Windows.Window]::GetWindow($this).Close() })
            [void]$row.Children.Add($b)
            $page = New-Object Windows.Controls.Button
            $page.Content = 'See on MusicBrainz'; $page.Tag = $v.Id; $page.Margin = '8,0,0,0'; $page.Padding = '12,7'; $page.VerticalAlignment = 'Center'
            $page.ToolTip = 'See this version on musicbrainz.org (track list, photos of the sleeve)'
            [Windows.Controls.Grid]::SetColumn($page, 2)
            $page.Add_Click({ Start-Process "https://musicbrainz.org/release/$($this.Tag)" })
            [void]$row.Children.Add($page)
            [void]$list.Children.Add($row)
        }
        $w.FindName('VKeep').Add_Click({ $w.Close() })
        [void]$w.ShowDialog()
        if ($pickedRef.Id -and $pickedRef.Id -ne $Item.Mbid) {
            Send-Lookup @{ Id = $Item.Id; ReleaseId = $pickedRef.Id }
            Set-Status "Getting the version you picked for $($Item.Artist) - $($Item.Title)..."
        }
    } finally { $script:Choosing = $false }
}

function Show-Help {
    <# Help, one page per topic (buttons along the top). -Topic opens a page, such as More. #>
    param([string]$Topic = 'Getting started', $Owner = $script:Window)
    $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="1100" Height="880" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="14.5" Background="{Card}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <DockPanel Margin="24,18,24,16">
    <WrapPanel x:Name="HelpTabs" DockPanel.Dock="Top" Margin="0,0,0,14"/>
    <Button x:Name="HelpClose" DockPanel.Dock="Bottom" Content="Close" HorizontalAlignment="Right" MinWidth="80" Margin="0,14,0,0" IsCancel="True" IsDefault="True"/>
    <Border BorderBrush="{Line}" BorderThickness="0,1,0,0" Padding="0,10,0,0">
      <ScrollViewer x:Name="HelpScroll" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="HelpHost" Margin="0,0,14,0" MaxWidth="880" HorizontalAlignment="Left"/></ScrollViewer>
    </Border>
  </DockPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
    $w = New-XamlWindow $x $Owner
    $w.Title = "$script:AppName Help"
    $pages = [ordered]@{}
    $name = ''
    foreach ($line in ($script:HelpText -split "`r?`n")) {
        if ($line -match '^=== (.+)$') { $name = $Matches[1]; $pages[$name] = New-Object System.Collections.Generic.List[string]; continue }
        if ($name) { $pages[$name].Add($line) }
    }
    $state = @{ Window = $w; Pages = $pages; Host = $w.FindName('HelpHost'); Scroll = $w.FindName('HelpScroll'); Tabs = $w.FindName('HelpTabs'); Buttons = @{} }
    $state.Show = {
        param($st, [string]$Page)
        $hostPanel = $st.Host
        $hostPanel.Children.Clear()
        foreach ($k in $st.Buttons.Keys) {
            $b = $st.Buttons[$k]
            if ($k -eq $Page) { $b.Style = $st.Window.FindResource('Accent') } else { $b.ClearValue([Windows.FrameworkElement]::StyleProperty) }
        }
        $title = New-Object Windows.Controls.TextBlock
        $title.Text = $Page; $title.FontSize = 22; $title.FontWeight = 'SemiBold'; $title.Margin = '0,0,0,4'
        [void]$hostPanel.Children.Add($title)
        foreach ($line in $st.Pages[$Page]) {
            if (-not $line.Trim()) { continue }
            $tb = New-Object Windows.Controls.TextBlock
            $tb.TextWrapping = 'Wrap'; $tb.LineHeight = 22
            if ($line -match '^## (.+)$') {
                $tb.Text = $Matches[1]; $tb.FontWeight = 'SemiBold'; $tb.FontSize = 16; $tb.Foreground = Get-Brush 'Accent'; $tb.Margin = '0,16,0,6'
                [void]$hostPanel.Children.Add($tb); continue
            }
            $mark = ''
            if ($line -match '^(\d+)\. (.+)$') { $mark = "$($Matches[1])."; $line = $Matches[2] }
            elseif ($line -match '^- (.+)$') { $mark = [string][char]0x2022; $line = $Matches[1] }
            if ($mark) {
                $row = New-Object Windows.Controls.DockPanel
                $row.Margin = '6,2,0,4'
                $m = New-Object Windows.Controls.TextBlock
                $m.Text = $mark; $m.Width = 26; $m.Foreground = Get-Brush 'Accent'; $m.FontWeight = 'SemiBold'; $m.LineHeight = 22
                [Windows.Controls.DockPanel]::SetDock($m, 'Left')
                $tb.Text = $line
                [void]$row.Children.Add($m); [void]$row.Children.Add($tb)
                [void]$hostPanel.Children.Add($row); continue
            }
            $tb.Text = $line; $tb.Margin = '0,0,0,6'
            [void]$hostPanel.Children.Add($tb)
        }
        $st.Scroll.ScrollToTop()
    }
    foreach ($p in $pages.Keys) {
        $b = New-Object Windows.Controls.Button
        $b.Content = $p; $b.Margin = '0,0,8,8'; $b.MinWidth = 90; $b.Tag = @{ St = $state; Page = $p }
        $b.Add_Click({ & $this.Tag.St.Show $this.Tag.St $this.Tag.Page })
        $state.Buttons[$p] = $b
        [void]$state.Tabs.Children.Add($b)
    }
    if (-not $pages.Contains($Topic)) { $Topic = @($pages.Keys)[0] }
    & $state.Show $state $Topic
    $w.FindName('HelpClose').Add_Click({ [Windows.Window]::GetWindow($this).Close() })
    [void]$w.ShowDialog()
}

