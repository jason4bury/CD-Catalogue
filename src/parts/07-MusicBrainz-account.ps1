# ---------------------------------------------------------------------------
#  MusicBrainz account: add a missing CD, and send your CDs to a collection
# ---------------------------------------------------------------------------
function Open-MbAddRelease([CdItem]$Item) {
    <# MusicBrainz's release editor takes its first values from a form posted to /release/add, so a small
       page with that form is saved to the temp folder and opened: it sends itself on to MusicBrainz. #>
    $go = Show-AppMessage ("This opens MusicBrainz's Add release page in your browser, with the barcode$(if ($Item.Album) { ', artist and album' }) filled in. " +
        "Sign in there with your MusicBrainz account, check the details, add the tracks and press Enter edit.`n`n" +
        "Once MusicBrainz has it (that can take a little while), Edit and Look up here fill in the rest and the cover.") -YesText 'Open MusicBrainz' -NoText 'Cancel'
    if (-not $go) { return }
    $fields = [ordered]@{ barcode = $Item.Barcode; 'mediums.0.format' = 'CD'; status = 'official'
                          edit_note = "Added from a CD in hand (barcode scanned with CD Catalogue: $script:RepoUrl)." }
    if ($Item.Album)  { $fields.name = $Item.Album }
    if ($Item.Artist) { $fields['artist_credit.names.0.name'] = $Item.Artist; $fields['artist_credit.names.0.artist.name'] = $Item.Artist }
    if ($Item.Label)  { $fields['labels.0.name'] = $Item.Label }
    if ($Item.Year -match '^\d{4}$') { $fields['events.0.date.year'] = $Item.Year }
    if ($Item.Discs -gt 1) { for ($d = 1; $d -lt $Item.Discs; $d++) { $fields["mediums.$d.format"] = 'CD' } }
    $inputs = ($fields.Keys | ForEach-Object { '<input type="hidden" name="{0}" value="{1}">' -f [Net.WebUtility]::HtmlEncode($_), [Net.WebUtility]::HtmlEncode([string]$fields[$_]) }) -join "`n"
    $html = @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Opening MusicBrainz</title></head>
<body onload="document.forms[0].submit()" style="font-family:sans-serif">
<p>Opening MusicBrainz's Add release page...</p>
<form method="post" action="https://musicbrainz.org/release/add">
$inputs
<noscript><button type="submit">Open MusicBrainz</button></noscript>
</form></body></html>
"@
    $file = Join-Path $env:TEMP 'CD Catalogue - add to MusicBrainz.html'
    [IO.File]::WriteAllText($file, $html, (New-Object Text.UTF8Encoding $false))
    Start-Process $file
    Set-Status "Opened MusicBrainz's Add release page for $($Item.Barcode)."
}

# Sign-in uses MusicBrainz's OAuth for installed applications: you register the app once in your
# MusicBrainz account and paste its client ID and secret here. Secrets and tokens are kept in
# settings.json encrypted for your Windows account (DPAPI); your MusicBrainz password never is.
Add-Type -AssemblyName System.Security
$script:MbAuth = 'https://musicbrainz.org/oauth2'
$script:MbOob = 'urn:ietf:wg:oauth:2.0:oob'
function Protect-Text([string]$Text) {
    if (-not $Text) { return '' }
    return [Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($Text), $null, 'CurrentUser'))
}
function Unprotect-Text([string]$Text) {
    if (-not $Text) { return '' }
    try { return [Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($Text), $null, 'CurrentUser')) }
    catch { Write-AppLog "A saved MusicBrainz sign-in couldn't be read: $($_.Exception.Message)"; return '' }
}

function Save-MbToken($Res) {
    $s = $script:Settings
    $s.MbAccess = Protect-Text ([string]$Res.access_token)
    if ($Res.refresh_token) { $s.MbRefresh = Protect-Text ([string]$Res.refresh_token) }
    $s.MbExpires = (Get-Date).AddSeconds([int]$Res.expires_in - 60).ToString('o')
    Save-AppSetting
}

function Get-MbToken {
    <# A current access token, refreshed when it has run out, or '' when not signed in. #>
    $s = $script:Settings
    $access = Unprotect-Text $s.MbAccess
    $until = [datetime]::MinValue; [void][datetime]::TryParse([string]$s.MbExpires, [ref]$until)
    if ($access -and $until -gt (Get-Date)) { return $access }
    $refresh = Unprotect-Text $s.MbRefresh
    if (-not $refresh) { return '' }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $res = Invoke-RestMethod -Method Post -Uri "$script:MbAuth/token" -UserAgent $script:Agent -TimeoutSec 20 -Body @{
        grant_type = 'refresh_token'; refresh_token = $refresh; client_id = $s.MbClientId; client_secret = (Unprotect-Text $s.MbClientSecret) }
    Save-MbToken $res
    return [string]$res.access_token
}

function Invoke-MbAccount([string]$Uri, [string]$Method = 'Get') {
    $tok = Get-MbToken
    if (-not $tok) { throw 'Not signed in to MusicBrainz.' }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $h = @{ Authorization = "Bearer $tok" }
    if ($Method -eq 'Get') { return Invoke-RestMethod -Uri $Uri -Headers $h -UserAgent $script:Agent -TimeoutSec 20 }
    return Invoke-WebRequest -Method $Method -Uri $Uri -Headers $h -UserAgent $script:Agent -TimeoutSec 30 -UseBasicParsing
}

function Show-Collection {
    $x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="600" SizeToContent="Height" ResizeMode="NoResize" ShowInTaskbar="False" WindowStartupLocation="CenterOwner"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Card}" Foreground="{Ink}">
  <Window.Resources>
STYLES
  </Window.Resources>
  <StackPanel Margin="22,8,22,18">
    <TextBlock TextWrapping="Wrap" LineHeight="20" Text="Send your CDs to a collection in your MusicBrainz account, so the CDs you own are listed on musicbrainz.org too. CDs MusicBrainz knows are sent; ones added by hand need Look up online first."/>

    <StackPanel x:Name="CSetup" Margin="0,16,0,0">
      <TextBlock FontWeight="SemiBold" Text="Connect your MusicBrainz account (once)"/>
      <TextBlock TextWrapping="Wrap" LineHeight="20" Margin="0,6,0,0">
        <Run Text="1. On MusicBrainz, sign in and "/><Hyperlink x:Name="CRegister" NavigateUri="https://musicbrainz.org/account/applications/register" Foreground="{Accent}">register an application</Hyperlink><Run Text=": any name (such as CD Catalogue), type Installed application. Then paste its OAuth client ID and secret here."/>
      </TextBlock>
      <Grid Margin="0,8,0,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="96"/><ColumnDefinition/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
        <TextBlock Text="Client ID" VerticalAlignment="Center"/><TextBox x:Name="CId" Grid.Column="1" Margin="0,3"/>
        <TextBlock Grid.Row="1" Text="Client secret" VerticalAlignment="Center"/><TextBox x:Name="CSecret" Grid.Row="1" Grid.Column="1" Margin="0,3"/>
      </Grid>
      <TextBlock TextWrapping="Wrap" LineHeight="20" Margin="0,10,0,0" Text="2. Press Sign in. MusicBrainz asks in your browser whether CD Catalogue may use your collections, then shows a code: paste it below and press Finish."/>
      <DockPanel Margin="0,8,0,0">
        <Button x:Name="CSignIn" Content="Sign in" DockPanel.Dock="Left"/>
        <Button x:Name="CFinish" Content="Finish" Style="{StaticResource Accent}" DockPanel.Dock="Right" Margin="8,0,0,0" MinWidth="80"/>
        <TextBox x:Name="CCode" ToolTip="The code MusicBrainz shows after you allow it"/>
      </DockPanel>
    </StackPanel>

    <StackPanel x:Name="CReady" Margin="0,16,0,0" Visibility="Collapsed">
      <DockPanel>
        <Button x:Name="CSignOut" Content="Sign out" DockPanel.Dock="Right" Margin="0" ToolTip="Forget the sign-in (and the client ID and secret) on this PC"/>
        <TextBlock x:Name="CUser" FontWeight="SemiBold" VerticalAlignment="Center"/>
      </DockPanel>
      <TextBlock Text="Your release collections: pick one" Foreground="{Soft}" Margin="0,12,0,4"/>
      <WrapPanel x:Name="CList"/>
      <TextBlock x:Name="CNone" TextWrapping="Wrap" Foreground="{Soft}" Visibility="Collapsed" Margin="0,4,0,0">
        <Run Text="You have no release collections yet."/>
        <Hyperlink x:Name="CMake" NavigateUri="https://musicbrainz.org/collection/create" Foreground="{Accent}">Make one on MusicBrainz</Hyperlink><Run Text=" (type Release), then press Refresh."/>
      </TextBlock>
    </StackPanel>

    <TextBlock x:Name="CNote" TextWrapping="Wrap" Foreground="{Soft}" Margin="0,14,0,0"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
      <Button x:Name="CRefresh" Content="Refresh" Visibility="Collapsed"/>
      <Button x:Name="CSend" Content="Send my CDs" Style="{StaticResource Accent}" Visibility="Collapsed" IsEnabled="False"/>
      <Button x:Name="CClose" Content="Close" MinWidth="80" Margin="0" IsCancel="True"/>
    </StackPanel>
  </StackPanel>
</Window>
'@.Replace('STYLES', $script:Styles)
    $w = New-XamlWindow $x $script:Window
    $w.Title = 'MusicBrainz collection'
    $c = @{}
    foreach ($n in 'CSetup', 'CReady', 'CId', 'CSecret', 'CSignIn', 'CCode', 'CFinish', 'CSignOut', 'CUser', 'CList', 'CNone', 'CNote', 'CRefresh', 'CSend', 'CClose', 'CRegister', 'CMake') { $c[$n] = $w.FindName($n) }
    $s = $script:Settings
    $render = { $w.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Render) }
    foreach ($l in 'CRegister', 'CMake') { $c[$l].Add_RequestNavigate({ param($o, $e) Start-Process $e.Uri.AbsoluteUri; $e.Handled = $true }) }
    $c.CId.Text = [string]$s.MbClientId
    $c.CSecret.Text = Unprotect-Text $s.MbClientSecret

    $pick = {
        param([string]$Id)
        foreach ($b in $c.CList.Children) { $b.Style = if ($b.Tag -eq $Id) { $w.FindResource('Accent') } else { $null } }
    }
    $loadLists = {
        $c.CList.Children.Clear(); $c.CNone.Visibility = 'Collapsed'; $c.CSend.IsEnabled = $false
        $c.CNote.Text = 'Getting your collections...'; & $render
        try {
            $res = Invoke-MbAccount "https://musicbrainz.org/ws/2/collection?editor=$([uri]::EscapeDataString([string]$s.MbUser))&limit=100&fmt=json"
            $lists = @($res.collections | Where-Object { $_.'entity-type' -eq 'release' })
        } catch { $c.CNote.Text = "Couldn't get your collections: $($_.Exception.Message)"; Write-AppLog "Collections: $($_.Exception.Message)"; return }
        foreach ($l in $lists) {
            $b = New-Object Windows.Controls.Button
            $b.Content = "$($l.name)  ($($l.'release-count'))"; $b.Tag = [string]$l.id; $b.Margin = '0,0,8,8'
            $b.Add_Click({ $s.MbCollection = [string]$this.Tag; $s.MbCollectionName = [string]$this.Content; Save-AppSetting; & $pick $this.Tag; $c.CSend.IsEnabled = $true })
            [void]$c.CList.Children.Add($b)
        }
        if (-not $lists.Count) { $c.CNone.Visibility = 'Visible' }
        if ($s.MbCollection -and @($lists | Where-Object { $_.id -eq $s.MbCollection }).Count) { & $pick $s.MbCollection; $c.CSend.IsEnabled = $true }
        elseif ($lists.Count -eq 1) { $s.MbCollection = [string]$lists[0].id; Save-AppSetting; & $pick $s.MbCollection; $c.CSend.IsEnabled = $true }
        $known = @($script:Items | Where-Object { $_.Mbid -and $_.Mbid -ne '-' }).Count
        $c.CNote.Text = "$known of your $($script:Items.Count) CDs are in MusicBrainz and can be sent. CDs already in the collection stay as they are."
    }
    $showState = {
        $signed = [bool](Unprotect-Text $s.MbRefresh) -and $s.MbUser
        $c.CSetup.Visibility = if ($signed) { 'Collapsed' } else { 'Visible' }
        foreach ($n in 'CReady', 'CRefresh', 'CSend') { $c[$n].Visibility = if ($signed) { 'Visible' } else { 'Collapsed' } }
        if ($signed) { $c.CUser.Text = "Signed in as $($s.MbUser)"; & $loadLists } else { $c.CNote.Text = '' }
    }

    $c.CSignIn.Add_Click({
        $id = $c.CId.Text.Trim(); $secret = $c.CSecret.Text.Trim()
        if (-not $id -or -not $secret) { $c.CNote.Text = 'Paste the client ID and secret from MusicBrainz first.'; return }
        $s.MbClientId = $id; $s.MbClientSecret = Protect-Text $secret; Save-AppSetting
        Start-Process ("$script:MbAuth/authorize?response_type=code&client_id=$([uri]::EscapeDataString($id))&redirect_uri=$([uri]::EscapeDataString($script:MbOob))" +
                       '&scope=profile%20collection&access_type=offline')
        $c.CNote.Text = 'Allow it in your browser, then paste the code MusicBrainz shows into the box and press Finish.'
        $c.CCode.Focus() | Out-Null
    })
    $c.CFinish.Add_Click({
        $code = $c.CCode.Text.Trim()
        if (-not $code) { $c.CNote.Text = 'Paste the code MusicBrainz showed, then press Finish.'; return }
        $c.CNote.Text = 'Signing in...'; & $render
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $res = Invoke-RestMethod -Method Post -Uri "$script:MbAuth/token" -UserAgent $script:Agent -TimeoutSec 20 -Body @{
                grant_type = 'authorization_code'; code = $code; redirect_uri = $script:MbOob; client_id = $s.MbClientId; client_secret = (Unprotect-Text $s.MbClientSecret) }
            Save-MbToken $res
            $me = Invoke-MbAccount "$script:MbAuth/userinfo"
            $s.MbUser = [string]$me.sub; Save-AppSetting
            Write-AppLog "Signed in to MusicBrainz as $($s.MbUser)"
            $c.CCode.Text = ''
            & $showState
        } catch {
            $c.CNote.Text = "Sign-in didn't work: $($_.Exception.Message). Check the client ID and secret, and use a fresh code (each one works once)."
            Write-AppLog "MusicBrainz sign-in: $($_.Exception.Message)"
        }
    })
    $c.CSignOut.Add_Click({
        if (-not (Show-AppMessage 'Forget the MusicBrainz sign-in on this PC? Your collection on MusicBrainz is not changed.' -YesText 'Sign out' -NoText 'Cancel' -Owner $w)) { return }
        foreach ($k in 'MbAccess', 'MbRefresh', 'MbExpires', 'MbUser', 'MbCollection', 'MbCollectionName', 'MbClientId', 'MbClientSecret') { $s.Remove($k) }
        Save-AppSetting
        $c.CId.Text = ''; $c.CSecret.Text = ''
        & $showState
    })
    $c.CRefresh.Add_Click({ & $loadLists })
    $c.CSend.Add_Click({
        $ids = @($script:Items | Where-Object { $_.Mbid -and $_.Mbid -ne '-' } | ForEach-Object { $_.Mbid } | Sort-Object -Unique)
        if (-not $ids.Count -or -not $s.MbCollection) { $c.CNote.Text = 'Pick a collection first (and look up your CDs, so MusicBrainz knows them).'; return }
        $c.CSend.IsEnabled = $false
        $sent = 0
        try {
            # MusicBrainz takes up to about 100 releases a time, and one request a second.
            for ($n = 0; $n -lt $ids.Count; $n += 100) {
                $chunk = $ids[$n..([math]::Min($n + 99, $ids.Count - 1))]
                $c.CNote.Text = "Sending $($n + 1) to $($n + $chunk.Count) of $($ids.Count)..."; & $render
                [void](Invoke-MbAccount "https://musicbrainz.org/ws/2/collection/$($s.MbCollection)/releases/$($chunk -join ';')?client=CD-Catalogue-$script:AppVersion" 'Put')
                $sent += $chunk.Count
                Start-Sleep -Milliseconds 1100
            }
            Write-AppLog "Sent $sent CDs to MusicBrainz collection $($s.MbCollection)"
            & $loadLists
            $c.CNote.Text = "Done: $sent CD$(if ($sent -ne 1) { 's' }) sent to your collection."
            Set-Status "Sent $sent CDs to your MusicBrainz collection." 'Good'
        } catch {
            $c.CNote.Text = "Sending stopped after ${sent}: $($_.Exception.Message)"
            Write-AppLog "Collection send: $($_.Exception.Message)"
        } finally { $c.CSend.IsEnabled = $true }
    })
    $c.CClose.Add_Click({ $w.Close() })
    $w.Add_ContentRendered({ & $showState })
    [void]$w.ShowDialog()
}

