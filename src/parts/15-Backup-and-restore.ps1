# ---------------------------------------------------------------------------
#  Backup and restore: the whole catalogue (CDs, covers, disc photos and what
#  More about found) in one .zip, and back again. Settings (the look and the
#  MusicBrainz sign-in) aren't included: the sign-in only works on this PC.
# ---------------------------------------------------------------------------
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

function Get-StoredPath([string]$Path) {
    <# A picture's path as kept in a backup: Covers\name for the app's own, else $null. #>
    if (-not $Path) { return $null }
    $full = [IO.Path]::GetFullPath($Path)
    if ($full.StartsWith($script:DataDir.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $full.Substring($script:DataDir.TrimEnd('\').Length + 1) }
    return $null
}

function New-CatalogueBackup([string]$ZipPath) {
    <# Writes the backup and returns how many CDs and pictures it holds. #>
    Save-Catalogue
    if (Test-Path -LiteralPath $ZipPath) { Remove-Item -LiteralPath $ZipPath -Force }
    $zip = [IO.Compression.ZipFile]::Open($ZipPath, 'Create')
    $pics = 0
    try {
        $added = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $rows = foreach ($i in $script:Items) {
            $r = [ordered]@{}; foreach ($p in $script:Fields) { $r[$p] = $i.$p }; $r.Tracks = $i.Tracks; $r.Discs = $i.Discs
            foreach ($p in 'Cover', 'Disc') {
                $v = [string]$i.$p
                if (-not $v -or $v -eq '-' -or -not (Test-Path -LiteralPath $v)) { continue }
                $rel = Get-StoredPath $v
                if (-not $rel) { $rel = "Covers\own-$($i.Id)-$p$([IO.Path]::GetExtension($v))" }   # a picture you chose from elsewhere
                if ($added.Add($rel)) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $v, ($rel -replace '\\', '/')); $pics++ }
                $r[$p] = $rel
            }
            [pscustomobject]$r
        }
        foreach ($sub in 'Info', 'Tracks') {
            $dir = Join-Path $script:DataDir $sub
            if (Test-Path -LiteralPath $dir) {
                foreach ($f in Get-ChildItem -LiteralPath $dir -File) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, "$sub/$($f.Name)") }
            }
        }
        $put = {
            param($Name, $Text)
            $en = $zip.CreateEntry($Name); $w = New-Object IO.StreamWriter ($en.Open(), (New-Object Text.UTF8Encoding $false)); $w.Write($Text); $w.Dispose()
        }
        & $put 'catalogue.json' (ConvertTo-Json @($rows) -Depth 3)
        & $put 'backup.json' (ConvertTo-Json ([ordered]@{ App = $script:AppName; Version = $script:AppVersion; Made = (Get-Date).ToString('s'); CDs = $script:Items.Count; Pictures = $pics }))
    } finally { $zip.Dispose() }
    return @{ CDs = $script:Items.Count; Pictures = $pics }
}

function Backup-Catalogue {
    if (-not $script:Items.Count) { [void](Show-AppMessage 'There are no CDs to back up yet.'); return }
    $dlg = New-Object Microsoft.Win32.SaveFileDialog
    $dlg.Filter = 'CD Catalogue backup (*.zip)|*.zip'; $dlg.DefaultExt = '.zip'; $dlg.AddExtension = $true
    $dlg.FileName = "CD Catalogue backup $((Get-Date).ToString('yyyy-MM-dd')).zip"
    if (-not $dlg.ShowDialog($script:Window)) { return }
    $script:Window.Cursor = 'Wait'
    try { $n = New-CatalogueBackup $dlg.FileName } finally { $script:Window.Cursor = $null }
    Write-AppLog "Backed up $($n.CDs) CDs and $($n.Pictures) pictures to $($dlg.FileName)"
    Set-Status "Backed up $($n.CDs) CD$(if ($n.CDs -ne 1) { 's' }) and $($n.Pictures) picture$(if ($n.Pictures -ne 1) { 's' }) to $($dlg.FileName)" 'Good'
}

function Restore-Catalogue {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'CD Catalogue backup (*.zip)|*.zip'
    if (-not $dlg.ShowDialog($script:Window)) { return }
    $zip = $null
    try {
        $zip = [IO.Compression.ZipFile]::OpenRead($dlg.FileName)
        $about = $zip.GetEntry('backup.json'); $cat = $zip.GetEntry('catalogue.json')
        if (-not $about -or -not $cat) { [void](Show-AppMessage "That isn't a CD Catalogue backup (it has no catalogue in it)."); return }
        $r = New-Object IO.StreamReader ($about.Open()); $meta = $r.ReadToEnd() | ConvertFrom-Json; $r.Dispose()
        $made = [datetime]::MinValue; [void][datetime]::TryParse([string]$meta.Made, [ref]$made)
        $when = if ($made -gt [datetime]::MinValue) { $made.ToString('d MMMM yyyy, HH:mm') } else { 'an unknown date' }
        $ask = "Replace your $($script:Items.Count) CD$(if ($script:Items.Count -ne 1) { 's' }) with the $($meta.CDs) CD$(if ($meta.CDs -ne 1) { 's' }) in this backup from $($when)?`n`n" +
               "Your catalogue as it is now is saved first, in the Backups folder beside it, so this can be undone."
        if (-not (Show-AppMessage $ask -YesText 'Restore' -NoText 'Cancel')) { return }
        $script:Window.Cursor = 'Wait'
        # A safety copy of what's there now.
        $keep = Join-Path $script:DataDir 'Backups'
        if (-not (Test-Path -LiteralPath $keep)) { New-Item -ItemType Directory -Path $keep -Force | Out-Null }
        $safety = Join-Path $keep "Before restore $((Get-Date).ToString('yyyy-MM-dd HHmmss')).zip"
        if ($script:Items.Count) { [void](New-CatalogueBackup $safety) }
        foreach ($en in $zip.Entries) {
            if (-not $en.Name -or $en.FullName -eq 'backup.json') { continue }
            $rel = $en.FullName -replace '/', '\'
            if ($rel -notmatch '^(catalogue\.json|(Covers|Info|Tracks)\\[^\\]+)$') { continue }   # nothing outside the data folder
            $to = Join-Path $script:DataDir $rel
            $dir = Split-Path -Parent $to; if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($en, $to, $true)
        }
        $zip.Dispose(); $zip = $null
        $script:Items.Clear()
        Read-Catalogue
        $script:DiscTried.Clear(); $script:TrackTried.Clear()
        [Windows.Data.CollectionViewSource]::GetDefaultView($script:Items).Refresh()
        Update-View; Update-Summary
        if ($script:Items.Count) { $script:UI.Grid.SelectedItem = @([Windows.Data.CollectionViewSource]::GetDefaultView($script:Items))[0] }
        Write-AppLog "Restored $($script:Items.Count) CDs from $($dlg.FileName) (the catalogue before it is in $safety)"
        Set-Status "Restored $($script:Items.Count) CD$(if ($script:Items.Count -ne 1) { 's' }) from the backup. Your catalogue as it was is in the Backups folder." 'Good'
    } catch {
        Write-AppLog "Restore: $($_.Exception.Message)"
        [void](Show-AppMessage "The backup couldn't be restored:`n$($_.Exception.Message)")
    } finally { if ($zip) { $zip.Dispose() }; $script:Window.Cursor = $null }
}

function Get-Places {
    <# Your places for Kept, from settings (Places, separated by semicolons). #>
    return @(([string]$script:Settings.Places) -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Show-Backup {
    $c = Show-AppChoice ("Back up saves your whole catalogue (CDs, notes, covers and disc photos) in one .zip file. Keep it somewhere safe, such as another drive or the cloud.`n`n" +
        "Restore puts a backup back, replacing the CDs here.") 'Back up' 'Restore' 'Backup and restore'
    if ($c -eq 1) { Backup-Catalogue } elseif ($c -eq 2) { Restore-Catalogue }
}

