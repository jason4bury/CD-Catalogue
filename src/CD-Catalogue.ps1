<#
.SYNOPSIS
    CD Catalogue - A searchable list of your CDs, with artist, album, year and cover.

.DESCRIPTION
    PowerShell/WPF tool for cataloguing a CD collection.

    Project layout (house style):
        <project>\Source\               the git repo (this script is in Source\src\)
        <project>\Source\assets\        icon (.ico) and logo (.png)
        <project>\Builds\               "CD Catalogue v<version>\" release folders, their zips and
                                        "CD Catalogue.lnk", made by Build.cmd (no exe)
    Settings and data: %APPDATA%\CD Catalogue

.NOTES
    Author:    Jason Rhodes
    Copyright: (c) 2026 Jason Rhodes - MIT licence (see LICENSE)
    Version:   see $script:AppVersion below and CHANGELOG.md
    Runs in Windows PowerShell 5.1 on an STA thread (WPF needs it).
#>

#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

# The version lives here and in CHANGELOG.md; Build.cmd stops if they disagree.
# Two-digit minor: 1.00, 1.01 ... 1.10. The release folder is "CD Catalogue v<version>".
$script:AppName     = 'CD Catalogue'
$script:AppVersion  = '1.11'
$script:Description = 'PowerShell/WPF tool for cataloguing a CD collection'
$script:Copyright   = 'Copyright (c) 2026 Jason Rhodes'
$script:RepoUrl     = 'https://github.com/jason4bury/CD-Catalogue'
$script:IsPrivate   = $false  # public tool: settings and data in %APPDATA%\<App Name>
$script:AppId       = 'jason4bury.CD-Catalogue'   # taskbar ID; the shortcut made by New-CDCatalogueShortcut.ps1 uses the same one

# ---------------------------------------------------------------------------
#  Where is everything? No exe: this script runs from Source\src\ (while
#  developing) or from a release folder, Builds\CD Catalogue v<version>\ (or
#  wherever the release zip was unpacked), with assets\ beside it.
# ---------------------------------------------------------------------------
# WPF needs an STA thread. Started any other way, restart in Windows PowerShell with -STA.
if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath $ps -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"")
    return
}

# One taskbar button with the tool's own icon (not PowerShell's), and pinning it pins the tool.
try {
    Add-Type -Namespace 'HomeTool' -Name 'Shell' -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);'
    [void][HomeTool.Shell]::SetCurrentProcessExplicitAppUserModelID($script:AppId)
} catch { Write-Verbose "No taskbar ID: $($_.Exception.Message)" }

$script:ProgramDir = Split-Path -Parent $PSCommandPath
$script:AssetsDir  = @((Join-Path $script:ProgramDir 'assets'), (Join-Path (Split-Path -Parent $script:ProgramDir) 'assets')) |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $script:AssetsDir) { $script:AssetsDir = Join-Path $script:ProgramDir 'assets' }

function Get-DataDir {
    <# Public tools: %APPDATA%\<App Name>. Private tools: <project>\Data, beside Source\ and
       Builds\, so nothing is written to the unencrypted drive. Never inside Source\ (keeps
       personal data out of git) or a release folder (each version has its own, so data kept
       there would be left behind by the next version). #>
    if (-not $script:IsPrivate) { return (Join-Path $env:APPDATA $script:AppName) }
    $up = Split-Path -Parent $script:ProgramDir
    # Source\src\<script> or Builds\<App> v<x.yy>\<script>: <project> is two levels up.
    if (@('Source', 'Builds') -contains (Split-Path -Leaf $up)) { return (Join-Path (Split-Path -Parent $up) 'Data') }
    return (Join-Path $script:ProgramDir 'Data')   # an unpacked release zip somewhere else
}
$script:DataDir      = Get-DataDir
$script:SettingsPath = Join-Path $script:DataDir 'settings.json'
$script:LogPath      = Join-Path $script:DataDir "$($script:AppName).log"
if (-not (Test-Path -LiteralPath $script:DataDir)) { New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

# The app is split into parts in src\parts (parts\ beside this script in a release folder),
# loaded here, in this order, into this script's own scope, so they work exactly as one script.
$script:PartsDir = Join-Path $script:ProgramDir 'parts'
. (Join-Path $script:PartsDir '01-Small-helpers.ps1')
. (Join-Path $script:PartsDir '02-Look.ps1')
. (Join-Path $script:PartsDir '03-Messages.ps1')
. (Join-Path $script:PartsDir '04-About-box.ps1')
. (Join-Path $script:PartsDir '05-Catalogue-and-look-ups.ps1')
. (Join-Path $script:PartsDir '06-Help.ps1')
. (Join-Path $script:PartsDir '07-MusicBrainz-account.ps1')
. (Join-Path $script:PartsDir '08-Which-version.ps1')
. (Join-Path $script:PartsDir '09-Add-and-edit.ps1')
. (Join-Path $script:PartsDir '10-More-about-this-CD.ps1')
. (Join-Path $script:PartsDir '11-Main-window.ps1')
. (Join-Path $script:PartsDir '12-Artists.ps1')
. (Join-Path $script:PartsDir '13-Search.ps1')
. (Join-Path $script:PartsDir '14-Disc-label.ps1')
. (Join-Path $script:PartsDir '15-Backup-and-restore.ps1')
. (Join-Path $script:PartsDir '16-Stats.ps1')
. (Join-Path $script:PartsDir '17-Track-lists.ps1')
. (Join-Path $script:PartsDir '18-Whats-missing.ps1')
. (Join-Path $script:PartsDir '19-Read-CD-and-export.ps1')

$script:Agent = "CD Catalogue/$script:AppVersion ( $script:RepoUrl )"

try {
    $window = New-XamlWindow $mainXaml
    $script:Window = $window
    # Opens big, to show as many CDs as the screen holds: the size you left it at, else most of the
    # screen. A window that was maximised opens maximised again.
    $area = [Windows.SystemParameters]::WorkArea
    $ww = 0.0; $wh = 0.0
    [void][double]::TryParse([string]$script:Settings.WinWidth, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$ww)
    [void][double]::TryParse([string]$script:Settings.WinHeight, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$wh)
    if ($ww -lt $window.MinWidth -or $wh -lt $window.MinHeight) { $ww = $area.Width * 0.92; $wh = $area.Height * 0.92 }
    $window.Width = [math]::Max($window.MinWidth, [math]::Min($ww, $area.Width))
    $window.Height = [math]::Max($window.MinHeight, [math]::Min($wh, $area.Height))
    if ($script:Settings.WinState -eq 'Maximized') { $window.Add_SourceInitialized({ $this.WindowState = 'Maximized' }) }
    $window.Title = "$script:AppName v$script:AppVersion"
    $icon = Get-AssetImage 'CD-Catalogue.ico'
    if ($icon) { $window.Icon = $icon }
    $ui = @{}
    foreach ($n in 'BtnCsv', 'BtnReport', 'BtnPick', 'BtnStats', 'BtnBackup', 'BtnCollection', 'BtnLook', 'BtnHelp', 'BtnAbout', 'TxtStatus', 'Progress', 'TxtSearch', 'TxtHint', 'BtnField', 'Key', 'KeyMb', 'KeyHand', 'KeyMbText', 'KeyHandText', 'BtnLookup', 'BtnAdd', 'TxtSummary', 'TxtTotals',
                   'TxtBarcode', 'BtnScan', 'BtnBatch', 'BtnDisc', 'TxtScanNote', 'Grid', 'BtnEdit', 'BtnRemove', 'BtnMb', 'BtnInfo', 'BtnVersions', 'DNoCover', 'DCover', 'DDisc', 'DHub', 'DHole', 'DAlbum', 'DArtist', 'DMeta', 'DNotes',
                   'ViewCovers', 'ViewList', 'ViewArtists', 'Wall', 'ListCard', 'ArtistCard', 'ArtistList', 'ArtCount', 'ArtName', 'ArtMeta', 'Disco', 'BtnGaps',
                   'Empty', 'EmptyTitle', 'EmptyText', 'Details') { $ui[$n] = $window.FindName($n) }
    # The wall's panel is the app's own type, so it's set here rather than in the XAML.
    $ui.Wall.ItemsPanel = New-Object Windows.Controls.ItemsPanelTemplate (New-Object Windows.FrameworkElementFactory ([CdWallPanel]))
    $ui.Disco.ItemsPanel = New-Object Windows.Controls.ItemsPanelTemplate (New-Object Windows.FrameworkElementFactory ([CdWallPanel]))
    $script:UI = $ui
    $setLook = { $ui.BtnLook.Content = switch ($script:Settings.Look) { 'Dark' { 'Look: Dark' } 'System' { 'Look: Auto' } default { 'Look: Light' } } }
    & $setLook
    $ui.BtnLook.ToolTip = 'Light, dark, or the same as Windows. Used the next time the app starts.'
    $ui.BtnLook.Add_Click({
        $script:Settings.Look = switch ($script:Settings.Look) { 'Light' { 'Dark' } 'Dark' { 'System' } default { 'Light' } }
        Save-AppSetting; & $setLook
        Set-Status 'Look saved. It is used the next time the app starts.'
    })
    $ui.BtnHelp.Add_Click({ Show-Help })
    $ui.BtnAbout.Add_Click({ Show-About -Owner $window })
    # A barcode scanner types the digits and presses Enter.
    $ui.TxtBarcode.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { Invoke-Safely { Add-Barcode }; $e.Handled = $true } })
    # In Scan several the button is Search: a barcode still in the box goes on the list first.
    $ui.BtnScan.Add_Click({ Invoke-Safely { if ($script:Batching -and $ui.TxtBarcode.Text.Trim()) { Add-Barcode }; if ($script:Batching) { Start-BatchSearch } else { Add-Barcode } } })
    $ui.BtnBatch.Add_Click({ Invoke-Safely { Switch-Batch } })
    $ui.BtnDisc.Add_Click({ Invoke-Safely { Read-DriveCd } })
    # Esc leaves Scan several (asking first if barcodes are waiting).
    $ui.TxtBarcode.Add_PreviewKeyDown({ param($s, $e) if ($e.Key -eq 'Escape' -and $script:Batching) { Invoke-Safely { Switch-Batch }; $e.Handled = $true } })
    $ui.BtnLookup.Add_Click({ Invoke-Safely { Start-LookupAll } })
    $ui.BtnAdd.Add_Click({ Invoke-Safely { Edit-Cd $null } })
    $ui.BtnEdit.Add_Click({ Invoke-Safely { Edit-Cd $ui.Grid.SelectedItem } })
    $ui.Grid.Add_MouseDoubleClick({ Invoke-Safely { if ($ui.Grid.SelectedItem) { Edit-Cd $ui.Grid.SelectedItem } } })
    $ui.BtnRemove.Add_Click({
        Invoke-Safely {
            $i = $ui.Grid.SelectedItem
            if (-not $i) { return }
            if (-not (Show-AppMessage "Take $($i.Artist) - $($i.Title) off the list?" -YesText 'Remove' -NoText 'Cancel')) { return }
            [void]$script:Items.Remove($i)
            Save-Catalogue; Update-Summary; Set-Status "Removed $($i.Artist) - $($i.Title) from the list."
        }
    })
    $ui.BtnMb.Add_Click({
        Invoke-Safely {
            $i = $ui.Grid.SelectedItem
            if (-not $i) { return }
            if ($i.Mbid -and $i.Mbid -ne '-') { Start-Process "https://musicbrainz.org/release/$($i.Mbid)" }
            elseif ($i.Barcode) { Open-MbAddRelease $i }
        }
    })
    $ui.BtnCollection.Add_Click({ Invoke-Safely { Show-Collection } })
    $ui.BtnStats.Add_Click({ Invoke-Safely { Show-Stats } })
    $ui.BtnPick.Add_Click({ Invoke-Safely { Select-RandomCd } })
    $ui.BtnGaps.Add_Click({ Invoke-Safely { Show-Gaps } })
    $ui.BtnBackup.Add_Click({ Invoke-Safely { Show-Backup } })
    $ui.BtnInfo.Add_Click({ Invoke-Safely { Show-Info $ui.Grid.SelectedItem } })
    $ui.BtnVersions.Add_Click({ Invoke-Safely { if ($ui.Grid.SelectedItem) { Show-Versions $ui.Grid.SelectedItem } } })
    $ui.BtnCsv.Add_Click({ Invoke-Safely { Export-List -Kind Csv } })
    $ui.BtnReport.Add_Click({ Invoke-Safely { Export-List -Kind Html } })
    # The wall and the list share one selection; the list's is the one the rest of the app reads.
    $ui.Grid.Add_SelectionChanged({
        $sel = $ui.Grid.SelectedItem
        if (-not [object]::ReferenceEquals($ui.Wall.SelectedItem, $sel)) {
            $ui.Wall.SelectedItem = $sel
            if ($sel -and $ui.Wall.IsVisible) { $ui.Wall.ScrollIntoView($sel) }
        }
        # In Artists, a CD picked anywhere (a new scan, a search) shows its artist.
        if ($sel -and $script:Settings.View -eq 'Artists' -and -not $script:ArtistFilling) {
            if ($script:DiscoKey -ne '*' -and (Get-ArtistKey $sel) -ne $script:DiscoKey) {
                $row = @($script:ArtistRows | Where-Object { $_.Key -eq (Get-ArtistKey $sel) }) | Select-Object -First 1
                if ($row) { $ui.ArtistList.SelectedItem = $row; $ui.ArtistList.ScrollIntoView($row) }
            }
            if (-not [object]::ReferenceEquals($ui.Disco.SelectedItem, $sel)) { $ui.Disco.SelectedItem = $sel; if ($ui.Disco.IsVisible) { $ui.Disco.ScrollIntoView($sel) } }
        }
        Show-Details
    })
    $ui.Wall.Add_SelectionChanged({ if (-not [object]::ReferenceEquals($ui.Grid.SelectedItem, $ui.Wall.SelectedItem)) { $ui.Grid.SelectedItem = $ui.Wall.SelectedItem } })
    $ui.Disco.Add_SelectionChanged({ if ($ui.Disco.SelectedItem -and -not [object]::ReferenceEquals($ui.Grid.SelectedItem, $ui.Disco.SelectedItem)) { $ui.Grid.SelectedItem = $ui.Disco.SelectedItem } })
    $ui.ArtistList.Add_SelectionChanged({ if (-not $script:ArtistFilling -and $ui.ArtistList.SelectedItem) { Invoke-Safely { Show-Artist $ui.ArtistList.SelectedItem } } })
    $ui.Disco.Add_MouseDoubleClick({
        param($s, $e)
        if ($e.OriginalSource.DataContext -is [CdItem]) { $cd = $e.OriginalSource.DataContext; Invoke-Safely { Edit-Cd $cd } }
    })
    $ui.Wall.Add_MouseDoubleClick({
        param($s, $e)
        # Only a double-click on a cover, not on the scroll bar.
        if ($e.OriginalSource.DataContext -is [CdItem]) { $cd = $e.OriginalSource.DataContext; Invoke-Safely { Edit-Cd $cd } }
    })
    $setView = {
        param([string]$View)
        $script:Settings.View = $View
        if ($View -eq 'Artists') { $script:DiscoKey = $null }   # Artists always opens on All artists
        Save-AppSetting; Update-Shelf
        $sel = $ui.Grid.SelectedItem
        if ($sel) {
            $window.UpdateLayout()
            if ($View -eq 'List') { $ui.Grid.ScrollIntoView($sel) } elseif ($View -eq 'Covers') { $ui.Wall.ScrollIntoView($sel) }
        }
    }
    if ($script:Settings.View -eq 'List') { $ui.ViewList.IsChecked = $true }
    if ($script:Settings.View -eq 'Artists') { $ui.ViewArtists.IsChecked = $true }
    $ui.ViewCovers.Add_Checked({ & $setView 'Covers' })
    $ui.ViewList.Add_Checked({ & $setView 'List' })
    $ui.ViewArtists.Add_Checked({ & $setView 'Artists' })
    $ui.TxtBarcode.Add_TextChanged({ $ui.TxtScanNote.Visibility = if ($ui.TxtBarcode.Text) { 'Collapsed' } else { 'Visible' } })
    $ui.BtnField.Add_Click({ Invoke-Safely { Show-FieldMenu } })
    # The key: click a kind to show only those CDs, click it again to show all.
    $ui.KeyMb.Tag = 'source:mb'; $ui.KeyHand.Tag = 'source:hand'
    $keyClick = { $ui.TxtSearch.Text = if ($ui.TxtSearch.Text.Trim() -eq $this.Tag) { '' } else { $this.Tag }; Invoke-Safely { Update-View } }
    $ui.KeyMb.Add_Click($keyClick); $ui.KeyHand.Add_Click($keyClick)
    # The search runs a moment after you stop typing, so a big collection isn't searched at every letter.
    $searchWait = New-Object Windows.Threading.DispatcherTimer
    $searchWait.Interval = [TimeSpan]::FromMilliseconds(220)
    $searchWait.Add_Tick({ $this.Stop(); Invoke-Safely { Update-View } })
    $ui.TxtSearch.Add_TextChanged({ $ui.TxtHint.Visibility = if ($ui.TxtSearch.Text) { 'Collapsed' } else { 'Visible' }; $searchWait.Stop(); $searchWait.Start() })
    $ui.Grid.ItemsSource = $script:Items
    $ui.Wall.ItemsSource = $script:Items
    # Artists has its own view of the same CDs: one artist, oldest first, and the search.
    $script:DiscoKey = $null; $script:SearchTest = $null; $script:ArtistRows = @(); $script:ArtistFilling = $false
    $script:DiscoView = New-Object Windows.Data.ListCollectionView -ArgumentList (, $script:Items)
    foreach ($sd in @(@('Year', 'Ascending'), @('Album', 'Ascending'))) { $script:DiscoView.SortDescriptions.Add((New-Object ComponentModel.SortDescription $sd[0], $sd[1])) }
    $script:DiscoSet = $null; $script:ArtistGroups = $null
    # The artist's CDs that the search shows (worked out once in Update-Artists); a CD added since then counts too.
    $script:DiscoView.Filter = [Predicate[object]]{ param($i)
        if ($script:DiscoKey -eq '*') { return (-not $script:SearchTest -or (& $script:SearchTest $i)) }   # All artists
        if ($null -eq $script:DiscoSet) { return $false }
        if ($script:DiscoSet.Contains($i)) { return $true }
        return ([string]$i.Artist).Trim().ToLowerInvariant() -eq $script:DiscoKey -and (-not $script:SearchTest -or (& $script:SearchTest $i)) }
    $ui.Disco.ItemsSource = $script:DiscoView
    $sortView = [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items)
    foreach ($sd in @(@('Artist', 'Ascending'), @('Year', 'Ascending'), @('Album', 'Ascending'))) { $sortView.SortDescriptions.Add((New-Object ComponentModel.SortDescription $sd[0], $sd[1])) }
    $timer = New-Object Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(250)
    $timer.Add_Tick({ try { Update-Worker; Step-Choose; Step-Disc; Step-Tracks } catch { Write-AppLog "Update: $($_.Exception.Message)" } })
    $window.Add_ContentRendered({
        Invoke-Safely {
            Read-Catalogue
            if ($script:Items.Count) { $ui.Grid.SelectedItem = @($sortView)[0] }
            Update-Summary
            Set-Status $(if ($script:Items.Count) { 'Scan a barcode to add a CD, or type in the search box to find one.' } else { 'Scan the barcode on the back of a CD to add it (or Add by hand for one with no barcode).' })
            $timer.Start()
            $ui.TxtBarcode.Focus() | Out-Null
        }
    })
    $window.Add_Closing({
        param($s, $e)
        if ($script:Batching -and $script:Batch.Count -and -not (Show-AppMessage "$($script:Batch.Count) scanned barcode$(if ($script:Batch.Count -ne 1) { 's have' } else { ' has' }) not been looked up yet. Close anyway?" -YesText 'Close' -NoText 'Keep scanning')) { $e.Cancel = $true; return }
        if ($script:Worker) { $script:Worker.Sync.Cancel = $true }
        # Remember the size for next time (the normal size when it's maximised).
        $b = if ($window.WindowState -eq 'Normal') { New-Object Windows.Rect $window.Left, $window.Top, $window.ActualWidth, $window.ActualHeight } else { $window.RestoreBounds }
        if ($b.Width -gt 0) {
            $script:Settings.WinWidth = $b.Width.ToString([Globalization.CultureInfo]::InvariantCulture)
            $script:Settings.WinHeight = $b.Height.ToString([Globalization.CultureInfo]::InvariantCulture)
        }
        $script:Settings.WinState = if ($window.WindowState -eq 'Maximized') { 'Maximized' } else { 'Normal' }
        Save-AppSetting
    })
    $window.Add_Closed({ $timer.Stop() })
    Write-AppLog "Started v$script:AppVersion from $script:ProgramDir"
    [void]$window.ShowDialog()
} catch {
    Write-AppLog "Error: $($_.Exception.Message)"
    [void][Windows.MessageBox]::Show("$script:AppName couldn't start:`n`n$($_.Exception.Message)`n`nDetails are in $script:LogPath", $script:AppName, 'OK', 'Error')
    exit 1
}
