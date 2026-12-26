# ---------------------------------------------------------------------------
#  Add / edit one CD
# ---------------------------------------------------------------------------
function Edit-Cd([CdItem]$Item) {
    $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="680" SizeToContent="Height" ResizeMode="NoResize" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Card}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <DockPanel Margin="22,8,22,18">
    <DockPanel DockPanel.Dock="Bottom" Margin="0,16,0,0">
      <Button x:Name="ELook" Content="Look up" DockPanel.Dock="Left" ToolTip="Fill in the details and cover from MusicBrainz (by barcode, else by artist and album)"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="EOk" Content="Save" Style="{StaticResource Accent}" MinWidth="90" IsDefault="True"/>
        <Button x:Name="ECancel" Content="Cancel" MinWidth="80" Margin="0" IsCancel="True"/>
      </StackPanel>
    </DockPanel>
    <TextBlock x:Name="ENote" DockPanel.Dock="Bottom" Foreground="{Soft}" TextWrapping="Wrap" Margin="0,10,0,0"/>
    <Border DockPanel.Dock="Right" Width="170" Height="170" Margin="18,0,0,0" Background="{Sleeve}" CornerRadius="14" VerticalAlignment="Top">
      <Grid>
        <TextBlock Text="No cover" Foreground="{Soft}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        <Image x:Name="ECoverImg" Stretch="Uniform"/>
      </Grid>
    </Border>
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="78"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
      <TextBlock Text="Barcode" VerticalAlignment="Center"/><TextBox x:Name="EBarcode" Grid.Column="1" Margin="0,3" Width="160" HorizontalAlignment="Left"/>
      <TextBlock Grid.Row="1" Text="Artist" VerticalAlignment="Center"/><TextBox x:Name="EArtist" Grid.Row="1" Grid.Column="1" Margin="0,3"/>
      <TextBlock Grid.Row="2" Text="Album" VerticalAlignment="Center"/><TextBox x:Name="EAlbum" Grid.Row="2" Grid.Column="1" Margin="0,3"/>
      <TextBlock Grid.Row="3" Text="Year" VerticalAlignment="Center"/><TextBox x:Name="EYear" Grid.Row="3" Grid.Column="1" Margin="0,3" Width="80" HorizontalAlignment="Left"/>
      <TextBlock Grid.Row="4" Text="Label" VerticalAlignment="Center"/><TextBox x:Name="ELabel" Grid.Row="4" Grid.Column="1" Margin="0,3"/>
      <TextBlock Grid.Row="5" Text="Genre" VerticalAlignment="Center"/><TextBox x:Name="EGenre" Grid.Row="5" Grid.Column="1" Margin="0,3"/>
      <TextBlock Grid.Row="6" Text="Tracks" VerticalAlignment="Center"/><TextBox x:Name="ETracks" Grid.Row="6" Grid.Column="1" Margin="0,3" Width="80" HorizontalAlignment="Left"/>
      <TextBlock Grid.Row="7" Text="Kept" VerticalAlignment="Center"/>
      <TextBox x:Name="EShelf" Grid.Row="7" Grid.Column="1" Visibility="Collapsed"/>
      <WrapPanel x:Name="EShelfChips" Grid.Row="7" Grid.Column="1" Margin="0,3" ToolTip="Where the CD is kept. Places... changes the list."/>
      <TextBlock Grid.Row="8" Text="Cover" VerticalAlignment="Center"/>
      <DockPanel Grid.Row="8" Grid.Column="1" Margin="0,3"><Button x:Name="ECoverPick" Content="Choose" DockPanel.Dock="Right" Margin="6,0,0,0" Padding="12,7"/><TextBox x:Name="ECover"/></DockPanel>
      <TextBlock Grid.Row="9" Text="Notes" VerticalAlignment="Top" Margin="0,8,0,0"/><TextBox x:Name="ENotes" Grid.Row="9" Grid.Column="1" Margin="0,3" Height="64" AcceptsReturn="True" TextWrapping="Wrap" VerticalContentAlignment="Top"/>
    </Grid>
  </DockPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
    $w = New-XamlWindow $x $script:Window
    $w.Title = if ($Item) { 'Edit CD' } else { 'Add CD' }
    $f = @{}; foreach ($n in 'EBarcode', 'EArtist', 'EAlbum', 'EYear', 'ELabel', 'EGenre', 'ETracks', 'EShelf', 'EShelfChips', 'ECover', 'ENotes', 'ENote', 'ECoverImg') { $f[$n] = $w.FindName($n) }
    if ($Item) {
        $f.EBarcode.Text = $Item.Barcode; $f.EArtist.Text = $Item.Artist; $f.EAlbum.Text = $Item.Album; $f.EYear.Text = $Item.Year; $f.ELabel.Text = $Item.Label
        $f.EGenre.Text = $Item.Genre; $f.ETracks.Text = if ($Item.Tracks) { [string]$Item.Tracks } else { '' }; $f.ECover.Text = $Item.Cover; $f.ENotes.Text = $Item.Notes; $f.EShelf.Text = $Item.Shelf
    }
    $state = @{ Mbid = $(if ($Item) { $Item.Mbid } else { '' }); Country = $(if ($Item) { $Item.Country } else { '' }); Discs = $(if ($Item) { $Item.Discs } else { 0 }) }
    # Kept: one of your places (or none), as buttons; Places... changes the list.
    $fillPlaces = {
        $chips = $f.EShelfChips; $chips.Children.Clear()
        $places = @(Get-Places)
        if ($f.EShelf.Text -and $places -notcontains $f.EShelf.Text) { $places += $f.EShelf.Text }   # a place no longer on the list
        foreach ($p in @('') + $places) {
            $bt = New-Object Windows.Controls.Button
            $bt.Content = if ($p) { $p } else { 'Not set' }; $bt.Tag = $p; $bt.Padding = '12,6'; $bt.Margin = '0,0,6,4'
            if ($p -eq $f.EShelf.Text) { $bt.Style = $w.FindResource('Accent') }
            $bt.Add_Click({ $f.EShelf.Text = [string]$this.Tag; & $fillPlaces })
            [void]$chips.Children.Add($bt)
        }
        $ed = New-Object Windows.Controls.Button
        $ed.Content = 'Places...'; $ed.Padding = '12,6'; $ed.Margin = '0,0,0,4'; $ed.Background = [Windows.Media.Brushes]::Transparent
        $ed.ToolTip = 'Change the list of places, such as Lounge; Spare room; Car'
        $ed.Add_Click({
            $now = (@(Get-Places) -join '; ')
            $new = Show-AppMessage "Where you keep your CDs, separated by semicolons (;). For example: Lounge; Spare room; Car" -Ask -Default $now -YesText 'Save' -NoText 'Cancel' -Owner $w
            if ($null -ne $new) { $script:Settings.Places = (@($new -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique) -join '; '); Save-AppSetting; & $fillPlaces }
        })
        [void]$chips.Children.Add($ed)
    }
    & $fillPlaces
    $showCover = { $f.ECoverImg.Source = Get-Picture $f.ECover.Text 300 }
    & $showCover
    $f.ECover.Add_TextChanged({ & $showCover })
    $w.FindName('ECoverPick').Add_Click({
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Filter = 'Pictures (*.jpg;*.jpeg;*.png)|*.jpg;*.jpeg;*.png'
        if ($dlg.ShowDialog($w)) { $f.ECover.Text = $dlg.FileName }
    })
    $w.FindName('ELook').Add_Click({
        $f.ENote.Text = 'Looking it up...'
        $w.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Render)
        $bc = ($f.EBarcode.Text -replace '\D', '')
        $job = if ($bc) { @{ Barcode = $bc } } else { @{ Id = 'x'; Artist = $f.EArtist.Text.Trim(); Album = $f.EAlbum.Text.Trim(); NeedCover = $true } }
        $sync = New-LookupSync; $sync.StopWhenEmpty = $true; $sync.Queue.Enqueue($job)
        & $script:LookupScan $sync $script:CoverDir $script:Agent
        $r = @($sync.Items)[0]
        if ($r -and $r.Found) {
            foreach ($pair in @(@('EArtist', 'Artist'), @('EAlbum', 'Album'), @('EYear', 'Year'), @('ELabel', 'Label'), @('ECover', 'Cover'))) { if ($r[$pair[1]]) { $f[$pair[0]].Text = $r[$pair[1]] } }
            if ($r.Tracks) { $f.ETracks.Text = [string]$r.Tracks }
            $state.Mbid = $r.Mbid; if ($r.Country) { $state.Country = $r.Country }; if ($r.Discs) { $state.Discs = $r.Discs }
            $f.ENote.Text = "Found in MusicBrainz$(if ($r.Matches -gt 1) { " (one of $($r.Matches) pressings with this barcode)" })$(if (-not $r.Cover) { '; no cover there' })."
        } elseif ($r -and $r.Failed) { $f.ENote.Text = "Couldn't look it up: $($r.Error)" }
        else { $f.ENote.Text = if ($bc) { 'That barcode is not in MusicBrainz. Type the details in by hand.' } else { 'Not found in MusicBrainz. Check the spelling of the artist and album.' } }
    })
    $script:EditSaved = $false
    $w.FindName('EOk').Add_Click({
        if (-not $f.EAlbum.Text.Trim() -and -not $f.EBarcode.Text.Trim()) { $f.ENote.Text = 'Type the album name (or a barcode) first.'; return }
        $script:EditSaved = $true; $w.Close()
    })
    $w.FindName('ECancel').Add_Click({ $w.Close() })
    [void]$w.ShowDialog()
    if (-not $script:EditSaved) { return }
    $new = -not $Item
    if ($new) { $Item = New-Object CdItem; $Item.Id = [guid]::NewGuid().ToString('N'); $Item.Added = (Get-Date).ToString('s') }
    $Item.Barcode = ($f.EBarcode.Text -replace '\D', ''); $Item.Artist = $f.EArtist.Text.Trim(); $Item.Album = $f.EAlbum.Text.Trim(); $Item.Year = $f.EYear.Text.Trim()
    $Item.Label = $f.ELabel.Text.Trim(); $Item.Genre = $f.EGenre.Text.Trim()
    $t = 0; [void][int]::TryParse($f.ETracks.Text.Trim(), [ref]$t); $Item.Tracks = $t
    $Item.Cover = $f.ECover.Text.Trim(); $Item.Notes = $f.ENotes.Text.Trim(); $Item.Shelf = $f.EShelf.Text.Trim(); $Item.Mbid = $state.Mbid; $Item.Country = $state.Country; $Item.Discs = [int]$state.Discs
    if ($new) { $script:Items.Add($Item) }
    Save-Catalogue
    [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items).Refresh()
    $script:UI.Grid.SelectedItem = $Item; $script:UI.Grid.ScrollIntoView($Item)
    Update-Summary; Show-Details
    Set-Status $(if ($new) { "Added $($Item.Artist) - $($Item.Title)." } else { "Saved $($Item.Artist) - $($Item.Title)." })
}

function Get-Picture([string]$Path, [int]$Width = 400) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $img = New-Object Windows.Media.Imaging.BitmapImage
        $img.BeginInit(); $img.StreamSource = New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes($Path)); $img.CacheOption = 'OnLoad'; $img.DecodePixelWidth = $Width; $img.EndInit(); $img.Freeze()
        return $img
    } catch { return $null }   # a picture that can't be read shows as none
}

