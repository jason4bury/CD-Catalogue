# ---------------------------------------------------------------------------
#  The catalogue: one line per physical CD, kept in catalogue.json in the data
#  folder. A CD is added by its barcode (a USB or Bluetooth barcode scanner
#  types it in, or type the number under the bars): MusicBrainz gives the
#  artist, album, year, label and tracks, and the Cover Art Archive the cover
#  (both free, no account needed). CDs without a barcode can be added by hand.
# ---------------------------------------------------------------------------
if (-not ('CdItem' -as [type])) {
    $wpf = @([Windows.Window], [Windows.Media.Visual], [Windows.DependencyObject], [Windows.Markup.XamlReader]) | ForEach-Object { $_.Assembly.Location }
    $wpf += [System.Xaml.XamlReader].Assembly.Location
    Add-Type -ReferencedAssemblies ($wpf | Select-Object -Unique) -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Specialized;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public class ArtistRow {
    public string Key { get; set; }
    public string Name { get; set; }
    public string Meta { get; set; }
    public string Sort { get; set; }
    public int Count { get; set; }
}

public class CdItem {
    public string YearText { get { return string.IsNullOrEmpty(Year) ? "Year unknown" : Year; } }
    static readonly ConcurrentDictionary<string, ImageSource> Small = new ConcurrentDictionary<string, ImageSource>();

    public string Id { get; set; }
    public string Barcode { get; set; }
    public string Artist { get; set; }
    public string Album { get; set; }
    public string Year { get; set; }
    public string Genre { get; set; }
    public string Label { get; set; }
    public string Country { get; set; }
    public int Tracks { get; set; }
    public int Discs { get; set; }
    public string Cover { get; set; }      // picture file saved in the app's Covers folder (or one you chose)
    public string Notes { get; set; }
    public string Shelf { get; set; }      // where the CD is kept: a shelf, box or room
    public string TrackText { get; set; }  // its track titles, one a line (kept in Tracks\, not in catalogue.json)
    public string Disc { get; set; }       // a photo of the disc itself (its label), or '-' when the Cover Art Archive has none
    public string DiscOf { get; set; }     // the MusicBrainz release that Disc was looked for (so a new version is looked again)
    public string DiscWhen { get; set; }   // when it was looked for: a CD with no photo is looked again a week later
    public string Added { get; set; }
    public string Mbid { get; set; }       // MusicBrainz release ('-' once looked up and not found)
    // For putting CDs in artist order: "The" skipped, and CDs with no artist last.
    public int NoArtist { get { return string.IsNullOrWhiteSpace(Artist) ? 1 : 0; } }
    public string ArtistSort { get { var a = (Artist ?? "").Trim().ToLowerInvariant();
        return a.StartsWith("the ", StringComparison.OrdinalIgnoreCase) ? a.Substring(4).TrimStart() : a; } }
    public bool FromMb { get { return !string.IsNullOrEmpty(Mbid) && Mbid != "-"; } }   // details from MusicBrainz, else typed in
    public string Source { get { return FromMb ? "MusicBrainz" : "By hand"; } }
    public string Shown { get { return Cover != null && Cover != "" && System.IO.File.Exists(Cover) ? Cover : null; } }
    public string Title { get { return Album != null && Album != "" ? Album : "(not found) " + Barcode; } }

    // The cover at tile size, kept: thousands of full-size covers would take gigabytes of memory.
    public ImageSource Thumb {
        get {
            string f = Shown;
            if (f == null) return null;
            try {
                string key = f + "|" + System.IO.File.GetLastWriteTimeUtc(f).Ticks;
                return Small.GetOrAdd(key, k => {
                    var b = new BitmapImage();
                    using (var s = System.IO.File.OpenRead(f)) {
                        b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.DecodePixelWidth = 260; b.StreamSource = s; b.EndInit();
                    }
                    b.Freeze();
                    return b;
                });
            } catch (Exception) { return null; }   // an unreadable picture shows as a plain disc
        }
    }
}

// The wall of covers: a grid that only makes the tiles on screen, so thousands of CDs stay quick.
// (WPF's WrapPanel makes every tile, and again after each scan.)
public class CdWallPanel : VirtualizingPanel, IScrollInfo {
    const double TileWidth = 166, TextHeight = 46;
    int cols = 1;
    double cellW = TileWidth, cellH = TileWidth + TextHeight, top;
    Size view, extent;

    protected override Size MeasureOverride(Size avail) {
        UIElementCollection kids = InternalChildren;   // has to be touched before the generator is used
        IItemContainerGenerator gen = ItemContainerGenerator;
        int n = ItemsControl.GetItemsOwner(this).Items.Count;
        double w = double.IsInfinity(avail.Width) ? TileWidth * 4 : avail.Width;
        double h = double.IsInfinity(avail.Height) ? 600 : avail.Height;
        cols = Math.Max(1, (int)(w / TileWidth));
        cellW = w / cols; cellH = cellW + TextHeight;
        double all = Math.Ceiling(n / (double)cols) * cellH;
        top = Math.Max(0, Math.Min(top, all - h));
        int first = Math.Max(0, (int)(top / cellH) - 1) * cols;
        int last = Math.Min(n - 1, ((int)((top + h) / cellH) + 2) * cols - 1);

        for (int i = kids.Count - 1; i >= 0; i--) {
            var pos = new GeneratorPosition(i, 0);
            int at = gen.IndexFromGeneratorPosition(pos);
            if (at < first || at > last) { gen.Remove(pos, 1); RemoveInternalChildRange(i, 1); }
        }
        if (n > 0 && last >= first) {
            GeneratorPosition start = gen.GeneratorPositionFromIndex(first);
            int c = start.Offset == 0 ? start.Index : start.Index + 1;
            using (gen.StartAt(start, GeneratorDirection.Forward, true)) {
                for (int i = first; i <= last; i++, c++) {
                    bool made;
                    var el = gen.GenerateNext(out made) as UIElement;
                    if (el == null) break;
                    if (made) {
                        if (c >= kids.Count) AddInternalChild(el); else InsertInternalChild(c, el);
                        gen.PrepareItemContainer(el);
                    }
                    el.Measure(new Size(cellW, cellH));
                }
            }
        }
        var nowView = new Size(w, h); var nowExtent = new Size(w, all);
        if (nowView != view || nowExtent != extent) {
            view = nowView; extent = nowExtent;
            if (ScrollOwner != null) ScrollOwner.InvalidateScrollInfo();
        }
        return nowView;
    }

    protected override Size ArrangeOverride(Size size) {
        IItemContainerGenerator gen = ItemContainerGenerator;
        for (int i = 0; i < InternalChildren.Count; i++) {
            int at = gen.IndexFromGeneratorPosition(new GeneratorPosition(i, 0));
            if (at >= 0) InternalChildren[i].Arrange(new Rect((at % cols) * cellW, (at / cols) * cellH - top, cellW, cellH));
        }
        return size;
    }

    protected override void OnItemsChanged(object sender, ItemsChangedEventArgs e) {
        if (e.Action == NotifyCollectionChangedAction.Remove || e.Action == NotifyCollectionChangedAction.Replace) {
            if (e.ItemUICount > 0) RemoveInternalChildRange(e.Position.Index, e.ItemUICount);
        } else if (e.Action == NotifyCollectionChangedAction.Move) {
            if (e.ItemUICount > 0) RemoveInternalChildRange(e.OldPosition.Index, e.ItemUICount);
        }
        InvalidateMeasure();
    }

    void Show(int index) {
        double y = (index / cols) * cellH;
        if (y < top) SetVerticalOffset(y);
        else if (y + cellH > top + view.Height) SetVerticalOffset(y + cellH - view.Height);
    }

    protected override void BringIndexIntoView(int index) {
        UpdateLayout(); Show(index); UpdateLayout();
    }

    public Rect MakeVisible(Visual v, Rect r) {
        for (int i = 0; i < InternalChildren.Count; i++) {
            UIElement el = InternalChildren[i];
            if (el == v || el.IsAncestorOf(v)) {
                int at = ItemContainerGenerator == null ? -1 : ((IItemContainerGenerator)ItemContainerGenerator).IndexFromGeneratorPosition(new GeneratorPosition(i, 0));
                if (at >= 0) { Show(at); return new Rect((at % cols) * cellW, (at / cols) * cellH - top, cellW, cellH); }
            }
        }
        return r;
    }

    public void SetVerticalOffset(double y) {
        y = Math.Max(0, Math.Min(y, extent.Height - view.Height));
        if (y == top) return;
        top = y;
        if (ScrollOwner != null) ScrollOwner.InvalidateScrollInfo();
        InvalidateMeasure(); InvalidateArrange();
    }
    public void SetHorizontalOffset(double x) { }
    public bool CanVerticallyScroll { get; set; }
    public bool CanHorizontallyScroll { get; set; }
    public ScrollViewer ScrollOwner { get; set; }
    public double ExtentWidth { get { return extent.Width; } }
    public double ExtentHeight { get { return extent.Height; } }
    public double ViewportWidth { get { return view.Width; } }
    public double ViewportHeight { get { return view.Height; } }
    public double HorizontalOffset { get { return 0; } }
    public double VerticalOffset { get { return top; } }
    public void LineUp() { SetVerticalOffset(top - 48); }
    public void LineDown() { SetVerticalOffset(top + 48); }
    public void PageUp() { SetVerticalOffset(top - view.Height); }
    public void PageDown() { SetVerticalOffset(top + view.Height); }
    public void MouseWheelUp() { SetVerticalOffset(top - 96); }
    public void MouseWheelDown() { SetVerticalOffset(top + 96); }
    public void LineLeft() { }
    public void LineRight() { }
    public void PageLeft() { }
    public void PageRight() { }
    public void MouseWheelLeft() { }
    public void MouseWheelRight() { }
}
'@
}

$script:CatalogPath = Join-Path $script:DataDir 'catalogue.json'
$script:CoverDir = Join-Path $script:DataDir 'Covers'
$script:Items = New-Object Collections.ObjectModel.ObservableCollection[CdItem]
$script:Fields = 'Id', 'Barcode', 'Artist', 'Album', 'Year', 'Genre', 'Label', 'Country', 'Cover', 'Notes', 'Added', 'Mbid', 'Disc', 'DiscOf', 'DiscWhen', 'Shelf'

function Save-Catalogue {
    try {
        @($script:Items | Select-Object ($script:Fields + 'Tracks', 'Discs')) | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $script:CatalogPath -Encoding UTF8
    } catch { Write-AppLog "catalogue.json couldn't be saved: $($_.Exception.Message)" }
}

$script:TrackDir = Join-Path $script:DataDir 'Tracks'   # each CD's track titles, for searching by song
function Read-Catalogue {
    if (-not (Test-Path -LiteralPath $script:CatalogPath)) { return }
    try {
        $saved = Get-Content -LiteralPath $script:CatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json   # kept in a variable: Windows PowerShell passes a JSON array on as one item
        foreach ($r in $saved) {
            $i = New-Object CdItem
            foreach ($p in $script:Fields) { $i.$p = [string]$r.$p }
            $i.Tracks = [int]$r.Tracks; $i.Discs = [int]$r.Discs
            foreach ($p in 'Cover', 'Disc') { if ($i.$p -and $i.$p -ne '-' -and -not [IO.Path]::IsPathRooted($i.$p)) { $i.$p = Join-Path $script:DataDir $i.$p } }
            if ($i.Mbid -and $i.Mbid -ne '-') {
                $tf = Join-Path $script:TrackDir "$($i.Mbid).txt"
                if (Test-Path -LiteralPath $tf) { $i.TrackText = [IO.File]::ReadAllText($tf) }
            }
            $script:Items.Add($i)
        }
    } catch { Write-AppLog "catalogue.json couldn't be read: $($_.Exception.Message)" }
}

# Look-ups run in the background (a runspace), one a second or so: MusicBrainz asks for at most one
# request a second and a name for the app, and answers 503 when it's busy (then we wait and retry).
# A job is a barcode ({ Barcode }, or { Barcode; ListOnly } for just its versions), a disc read from the
# drive ({ DiscId; Toc }), one version to switch
# a CD to ({ Id; ReleaseId }) or a CD to complete ({ Id; Artist; Album; NeedCover }).
$script:LookupScan = {
    param($Sync, [string]$CoverDir, [string]$Agent)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    if (-not (Test-Path -LiteralPath $CoverDir)) { New-Item -ItemType Directory -Path $CoverDir -Force | Out-Null }
    function Get-Mb([string]$Url) {
        for ($try = 1; ; $try++) {
            try { return Invoke-RestMethod -Uri $Url -UserAgent $Agent -TimeoutSec 20 }
            catch { if ($try -ge 6 -or "$($_.Exception.Message)" -notmatch '503') { throw }; Start-Sleep -Seconds (4 * $try) }
        }
    }
    function Get-Cover([string]$Release, [string]$Group) {
        foreach ($u in @("https://coverartarchive.org/release/$Release/front-500", "https://coverartarchive.org/release-group/$Group/front-500")) {
            if ($u -match '/$|//front') { continue }
            $file = Join-Path $CoverDir "$Release.jpg"
            try { Invoke-WebRequest -Uri $u -UserAgent $Agent -OutFile $file -UseBasicParsing -TimeoutSec 30; return $file }
            catch { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
        }
        return ''
    }
    # One version (pressing) of a CD, for the "Which version is yours?" window.
    function ConvertTo-Version($R) {
        $fmt = @($R.media | ForEach-Object { [string]$_.format } | Where-Object { $_ } | Group-Object | ForEach-Object { if ($_.Count -gt 1) { "$($_.Count) x $($_.Name)" } else { $_.Name } }) -join ' + '
        $tracks = [int]$R.'track-count'; if (-not $tracks) { $tracks = [int](@($R.media | ForEach-Object { [int]$_.'track-count' }) | Measure-Object -Sum).Sum }
        return @{ Id = [string]$R.id; Title = [string]$R.title; Date = [string]$R.date; Country = [string]$R.country
                  Artist = (@($R.'artist-credit' | ForEach-Object { [string]$_.name + [string]$_.joinphrase }) -join '').Trim()
                  Label = (@($R.'label-info' | ForEach-Object { [string]$_.label.name } | Where-Object { $_ }) | Select-Object -Unique) -join ', '
                  CatNo = (@($R.'label-info' | ForEach-Object { [string]$_.'catalog-number' } | Where-Object { $_ }) | Select-Object -Unique) -join ', '
                  Format = $fmt; Tracks = $tracks; Status = [string]$R.status; Packaging = [string]$R.packaging; Note = [string]$R.disambiguation }
    }
    try {
        while (-not $Sync.Cancel) {
            $j = $null
            if (-not $Sync.Queue.TryDequeue([ref]$j)) { if ($Sync.StopWhenEmpty) { break }; Start-Sleep -Milliseconds 250; continue }
            $Sync.Now = if ($j.Barcode) { "barcode $($j.Barcode)" } elseif ($j.DiscId) { 'the CD in the drive' } else { "$($j.Artist) - $($j.Album)" }
            $res = @{ Job = $j; Found = $false; Failed = $false; Matches = 0 }
            try {
                if ($j.Barcode -or $j.ReleaseId -or $j.DiscId) {
                    if ($j.ReleaseId) {
                        # The version you picked.
                        $rel = Get-Mb ("https://musicbrainz.org/ws/2/release/$($j.ReleaseId)?inc=artist-credits+labels+media+release-groups&fmt=json")
                        $res.Matches = 1
                    } else {
                        if ($j.DiscId) {
                            # The CD in the drive: its Disc ID, with its track layout so a near match is found too.
                            $r = $null
                            try { $r = Get-Mb ("https://musicbrainz.org/ws/2/discid/$($j.DiscId)?toc=$($j.Toc)&cdstubs=no&inc=artist-credits+labels+release-groups&fmt=json") }
                            catch { if ("$($_.Exception.Message)" -notmatch '404') { throw } }
                            $all = @(if ($r) { @($r.releases) | Where-Object { $_ } })
                        } else {
                            $r = Get-Mb ('https://musicbrainz.org/ws/2/release/?fmt=json&limit=25&query=barcode:' + [Uri]::EscapeDataString($j.Barcode))
                            $all = @($r.releases | Where-Object { [int]$_.score -ge 90 })
                        }
                        $res.Matches = $all.Count
                        # Several versions (pressings) can share a barcode: start with a CD one, and offer the others.
                        $cds = @($all | Where-Object { @($_.media | Where-Object { $_.format -match 'CD' }).Count })
                        $rel = @($cds + $all) | Select-Object -First 1
                        if ($all.Count -gt 1 -or $j.ListOnly) { $res.Versions = @(@($cds + @($all | Where-Object { $cds -notcontains $_ })) | ForEach-Object { ConvertTo-Version $_ }) }
                        if ($j.ListOnly) { $res.Found = [bool]$all.Count; $rel = $null }
                    }
                    if ($rel) {
                        $res.Found = $true
                        $res.Mbid = [string]$rel.id
                        $res.Barcode = [string]$rel.barcode
                        $res.Album = [string]$rel.title
                        $res.Artist = (@($rel.'artist-credit' | ForEach-Object { [string]$_.name + [string]$_.joinphrase }) -join '').Trim()
                        if ([string]$rel.date -match '^(\d{4})') { $res.Year = $Matches[1] }
                        elseif ($rel.'release-group'.id) {
                            # This pressing has no date: take the album's first release.
                            Start-Sleep -Milliseconds 1600
                            try { $g = Get-Mb ("https://musicbrainz.org/ws/2/release-group/$($rel.'release-group'.id)?fmt=json"); if ([string]$g.'first-release-date' -match '^(\d{4})') { $res.Year = $Matches[1] } } catch { Write-Verbose 'no group date' }
                        }
                        $res.Country = [string]$rel.country
                        $res.Label = (@($rel.'label-info' | ForEach-Object { [string]$_.label.name } | Where-Object { $_ }) | Select-Object -Unique) -join ', '
                        $res.Tracks = [int]$rel.'track-count'
                        if (-not $res.Tracks) { $res.Tracks = [int](@($rel.media | ForEach-Object { [int]$_.'track-count' }) | Measure-Object -Sum).Sum }
                        $res.Discs = @($rel.media).Count
                        $res.Cover = Get-Cover $res.Mbid ([string]$rel.'release-group'.id)
                    }
                } else {
                    $q = 'release:"' + ($j.Album -replace '"', '') + '"' + $(if ($j.Artist) { ' AND artist:"' + ($j.Artist -replace '"', '') + '"' } else { '' }) + ' AND format:CD'
                    $r = Get-Mb ('https://musicbrainz.org/ws/2/release/?fmt=json&limit=1&query=' + [Uri]::EscapeDataString($q))
                    $rel = @($r.releases) | Where-Object { [int]$_.score -ge 90 } | Select-Object -First 1
                    if ($rel) {
                        $res.Found = $true
                        $res.Mbid = [string]$rel.id
                        if ([string]$rel.date -match '^(\d{4})') { $res.Year = $Matches[1] }
                        $res.Label = (@($rel.'label-info' | ForEach-Object { [string]$_.label.name } | Where-Object { $_ }) | Select-Object -Unique) -join ', '
                        $res.Tracks = [int]$rel.'track-count'
                        if ($j.NeedCover) { $res.Cover = Get-Cover $res.Mbid ([string]$rel.'release-group'.id) }
                    }
                }
            } catch { $res.Failed = $true; $res.Error = $_.Exception.Message }
            [void]$Sync.Items.Add($res)
            $Sync.Done++
            Start-Sleep -Milliseconds 1600
        }
    } finally { $Sync.Finished = $true }
}
# "More about this CD": one look-up in the background for the CD's track listing and release
# details (MusicBrainz), the album and the artist (MusicBrainz, then Wikipedia through Wikidata).
# Kept in the Info folder so it opens at once next time, and works offline.
$script:InfoScan = {
    param($Sync, [string]$Mbid, [string]$ArtistName, [string]$Agent, [string]$Lang)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    function Get-Json([string]$Url) {
        for ($try = 1; ; $try++) {
            try { return Invoke-RestMethod -Uri $Url -UserAgent $Agent -TimeoutSec 20 }
            catch { if ($try -ge 5 -or "$($_.Exception.Message)" -notmatch '503') { throw }; Start-Sleep -Seconds (3 * $try) }
        }
    }
    function Get-Mb([string]$Path) { Start-Sleep -Milliseconds 1100; return Get-Json ("https://musicbrainz.org/ws/2/$Path" + $(if ($Path -match '\?') { '&' } else { '?' }) + 'fmt=json') }
    function Get-Link($Rels, [string]$Type) { return [string](@($Rels | Where-Object { $_.type -eq $Type -and $_.url.resource }) | Select-Object -First 1).url.resource }
    function Get-Genres($Obj) { return @(@($Obj.genres) | Where-Object { $_.name } | Sort-Object { [int]$_.count } -Descending | Select-Object -First 5 | ForEach-Object { [string]$_.name }) }
    function Get-Wiki($Rels) {
        # The Wikipedia introduction, in the language Windows uses when there is a page in it, else English.
        try {
            $title = ''; $site = ''
            $wd = Get-Link $Rels 'wikidata'
            if ($wd -match '(Q\d+)$') {
                $q = $Matches[1]
                $e = Get-Json "https://www.wikidata.org/wiki/Special:EntityData/$q.json"
                foreach ($l in @($Lang, 'en') | Select-Object -Unique) {
                    $sl = $e.entities.$q.sitelinks."${l}wiki"
                    if ($sl.title) { $title = [string]$sl.title; $site = $l; break }
                }
            }
            if (-not $title) {
                $wp = Get-Link $Rels 'wikipedia'
                if ($wp -match '^https?://(\w+)\.wikipedia\.org/wiki/(.+)$') { $site = $Matches[1]; $title = [Uri]::UnescapeDataString($Matches[2]) }
            }
            if (-not $title) { return $null }
            $s = Get-Json ("https://$site.wikipedia.org/api/rest_v1/page/summary/" + [Uri]::EscapeDataString($title.Replace(' ', '_')))
            if (-not $s.extract) { return $null }
            # The summary drops pronunciations and the like, leaving gaps such as "Yorke ;": close them up.
            $text = ([string]$s.extract -replace '\(\s*[;,]?\s*\)', '' -replace '\s+([;,.])', '$1' -replace '\s{2,}', ' ').Trim()
            return @{ Text = $text; Url = [string]$s.content_urls.desktop.page }
        } catch { return $null }   # no Wikipedia summary: the info shows without one
    }
    try {
        $res = @{ Cd = $null; Artist = $null; Fetched = (Get-Date).ToString('s') }
        $artistId = ''
        if ($Mbid -and $Mbid -ne '-') {
            $Sync.Now = 'Getting the track listing from MusicBrainz...'
            $r = Get-Mb "release/$($Mbid)?inc=artist-credits+recordings+labels+release-groups+url-rels"
            $rg = $r.'release-group'
            $artistId = [string](@($r.'artist-credit')[0].artist.id)
            $cd = @{ Title = [string]$r.title; Date = [string]$r.date; Country = [string]$r.country; Status = [string]$r.status; Packaging = [string]$r.packaging
                     Barcode = [string]$r.barcode; Disambiguation = [string]$r.disambiguation; Url = "https://musicbrainz.org/release/$Mbid"
                     Artist = (@($r.'artist-credit' | ForEach-Object { [string]$_.name + [string]$_.joinphrase }) -join '').Trim()
                     Labels = @(@($r.'label-info') | Where-Object { $_.label.name } | ForEach-Object { ([string]$_.label.name + $(if ($_.'catalog-number') { " ($($_.'catalog-number'))" })) } | Select-Object -Unique)
                     Discs = @(); Type = ''; First = ''; Genres = @(); Wiki = $null; Discogs = '' }
            $media = @($r.media)
            $fmt = @($media | ForEach-Object { [string]$_.format } | Where-Object { $_ })
            $cd.Format = (@($fmt | Group-Object | ForEach-Object { if ($_.Count -gt 1) { "$($_.Count) x $($_.Name)" } else { $_.Name } })) -join ' + '
            foreach ($m in $media) {
                $tracks = @(@($m.tracks) | ForEach-Object {
                    $ms = [int64]$_.length
                    @{ No = [string]$_.number; Title = [string]$_.title; Length = $(if ($ms -gt 0) { '{0}:{1:00}' -f [math]::Floor($ms / 60000), [math]::Floor(($ms % 60000) / 1000) } else { '' })
                       Artist = (@($_.'artist-credit' | ForEach-Object { [string]$_.name + [string]$_.joinphrase }) -join '').Trim() }
                })
                $cd.Discs += , @{ Name = $(if ($media.Count -gt 1) { "Disc $($m.position)$(if ($m.title) { ": $($m.title)" })" } else { [string]$m.title }); Tracks = $tracks }
            }
            $cd.Discogs = Get-Link $r.relations 'discogs'
            if ($rg.id) {
                $Sync.Now = 'Getting the album from MusicBrainz...'
                $g = Get-Mb "release-group/$($rg.id)?inc=url-rels+genres"
                $cd.First = [string]$g.'first-release-date'
                $cd.Type = (@([string]$g.'primary-type') + @($g.'secondary-types') | Where-Object { $_ }) -join ', '
                $cd.Genres = Get-Genres $g
                if (-not $cd.Discogs) { $cd.Discogs = Get-Link $g.relations 'discogs' }
                $Sync.Now = 'Getting the album from Wikipedia...'
                $cd.Wiki = Get-Wiki $g.relations
            }
            $res.Cd = $cd
        }
        if (-not $artistId -and $ArtistName) {
            $Sync.Now = 'Finding the artist in MusicBrainz...'
            $a = Get-Mb ('artist/?limit=1&query=' + [Uri]::EscapeDataString('artist:"' + ($ArtistName -replace '"', '') + '"'))
            $artistId = [string](@($a.artists | Where-Object { [int]$_.score -ge 95 }) | Select-Object -First 1).id
        }
        if ($artistId -and $artistId -ne '89ad4ac3-39f7-470e-963a-56509c546377') {   # not "Various Artists"
            $Sync.Now = 'Getting the artist from MusicBrainz...'
            $a = Get-Mb "artist/$($artistId)?inc=url-rels+artist-rels+genres"
            $span = $a.'life-span'
            $art = @{ Name = [string]$a.name; Type = [string]$a.type; Disambiguation = [string]$a.disambiguation; Country = [string]$a.area.name; From = [string]$a.'begin-area'.name
                      Begin = [string]$span.begin; End = [string]$span.end; Ended = [bool]$span.ended; Genres = (Get-Genres $a)
                      Url = "https://musicbrainz.org/artist/$artistId"; Home = (Get-Link $a.relations 'official homepage'); Discogs = (Get-Link $a.relations 'discogs')
                      Members = @(); MemberOf = @(); Wiki = $null }
            $year = { param($d) if ([string]$d -match '^(\d{4})') { $Matches[1] } else { '' } }
            # One line per person (or band), with each spell: "Christine McVie (1970-1995, 1997-2022)".
            foreach ($dir in 'backward', 'forward') {
                $names = [ordered]@{}
                foreach ($rel in @($a.relations | Where-Object { $_.type -eq 'member of band' -and $_.direction -eq $dir -and $_.artist.name })) {
                    $b = & $year $rel.begin; $e = if ($rel.ended) { & $year $rel.end } else { 'now' }
                    $spell = if (-not $b -and $e -eq 'now') { '' } elseif ($b -eq $e) { $b } else { "$b-$e" }
                    $n = [string]$rel.artist.name
                    if (-not $names.Contains($n)) { $names[$n] = @() }
                    if ($spell -and $spell -ne '-') { $names[$n] += $spell }
                }
                $lines = @($names.Keys | ForEach-Object { $_ + $(if ($names[$_].Count) { " ($((@($names[$_] | Select-Object -Unique)) -join ', '))" }) })
                if ($dir -eq 'backward') { $art.Members = $lines } else { $art.MemberOf = $lines }
            }
            $Sync.Now = 'Getting the artist from Wikipedia...'
            $art.Wiki = Get-Wiki $a.relations
            $res.Artist = $art
        }
        $Sync.Result = $res
    } catch { $Sync.Error = $_.Exception.Message }
    finally { $Sync.Finished = $true }
}
#endregion CATALOGUE

