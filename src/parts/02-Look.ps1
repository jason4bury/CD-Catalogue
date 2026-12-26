# ---------------------------------------------------------------------------
#  Look: Light, Dark or System (follow Windows). Used from the next start.
# ---------------------------------------------------------------------------
$script:Settings = Get-AppSetting
function Test-DarkLook {
    switch ($script:Settings.Look) {
        'Dark' { return $true }
        'System' {
            try { return ([int](Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop).AppsUseLightTheme -eq 0) }
            catch { return $false }   # no Windows look setting to read: use the light look
        }
        default { return $false }
    }
}
$script:Dark = Test-DarkLook
$script:Palette = if ($script:Dark) {
    @{ Page = '#101B1C'; Card = '#182728'; Line = '#2B3F40'; Ink = '#EAF2F0'; Soft = '#93A9A6'; Accent = '#F4B740'; AccentInk = '#17201F'
       Field = '#213435'; Chip = '#223637'; Hover = '#263D3E'; Select = '#31504F'; Thumb = '#3C5756'; ScrollThumb = '#3C5756'; Sleeve = '#213435'; Disc = '#45615F'
       Rail = '#0A1314'; RailInk = '#DCE9E6'; RailMark = '#F4B740'; RailHover = '#1A2A2B'
       Good = '#5FD3A0'; Warn = '#F0A85C'; Bad = '#F07178' }
} else {
    @{ Page = '#E9F0EE'; Card = '#FBFDFC'; Line = '#C5D5D1'; Ink = '#142625'; Soft = '#536966'; Accent = '#0C6663'; AccentInk = '#FFFFFF'
       Field = '#EBF1EF'; Chip = '#E3ECEA'; Hover = '#D8E6E2'; Select = '#C0DCD6'; Thumb = '#AFC4BF'; ScrollThumb = '#758B87'; Sleeve = '#D3E1DE'; Disc = '#9DB8B3'
       Rail = '#0B3C3D'; RailInk = '#E3EFEC'; RailMark = '#F4B740'; RailHover = '#165051'
       Good = '#146C45'; Warn = '#8A4F00'; Bad = '#B3261E' }
}
$script:BrushConv = New-Object Windows.Media.BrushConverter
function Get-Brush([string]$Key) { return $script:BrushConv.ConvertFromString($script:Palette[$Key]) }

function Set-TitleBar([Windows.Window]$Window) {
    <# The window's own shape: rounded corners and a hairline edge (Windows 11; older Windows ignores it). #>
    try {
        if (-not ('CdDwm' -as [type])) { Add-Type -Namespace '' -Name 'CdDwm' -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr h, int a, ref int v, int s);' }
        $h = (New-Object Windows.Interop.WindowInteropHelper $Window).EnsureHandle()
        $on = [int]$script:Dark; [void][CdDwm]::DwmSetWindowAttribute($h, 20, [ref]$on, 4)
        $round = 2; [void][CdDwm]::DwmSetWindowAttribute($h, 33, [ref]$round, 4)
        $c = $script:Palette.Line                                                   # #RRGGBB, wanted as 0x00BBGGRR
        $edge = [Convert]::ToInt32($c.Substring(5, 2) + $c.Substring(3, 2) + $c.Substring(1, 2), 16)
        [void][CdDwm]::DwmSetWindowAttribute($h, 34, [ref]$edge, 4)
    } catch { Write-Verbose 'no rounded corners' }
}

function Expand-Xaml([string]$Xaml) {
    <# Puts the look's colours into a window's XAML ({Page}, {Ink} ...). #>
    foreach ($k in $script:Palette.Keys) { $Xaml = $Xaml.Replace("{$k}", $script:Palette[$k]) }
    return $Xaml
}

# Every window draws its own top strip instead of Windows' title bar. It can still be dragged, snapped,
# double-clicked to maximise and resized from its edges. The main window's content runs up behind the strip.
$script:FrameXaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework" TextElement.Foreground="{Ink}">
  <Grid.Resources>
    <Style x:Key="Dot" TargetType="Button">
      <Setter Property="Width" Value="30"/><Setter Property="Height" Value="30"/><Setter Property="Margin" Value="6,0,0,0"/>
      <Setter Property="Focusable" Value="False"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="shell:WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Grid>
          <Ellipse x:Name="E" Fill="{Chip}"/>
          <Path x:Name="P" Data="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Stroke="{Ink}" StrokeThickness="1.4"
                StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stretch="None" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="E" Property="Fill" Value="{Accent}"/><Setter TargetName="P" Property="Stroke" Value="{AccentInk}"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
  </Grid.Resources>
  <Grid.RowDefinitions><RowDefinition Height="48"/><RowDefinition/></Grid.RowDefinitions>
  <ContentPresenter x:Name="Body" Grid.Row="1"/>
  <TextBlock x:Name="Caption" Text="{Binding Title, RelativeSource={RelativeSource AncestorType=Window}}" FontSize="16" FontWeight="SemiBold"
             VerticalAlignment="Center" Margin="22,4,140,0" TextTrimming="CharacterEllipsis" IsHitTestVisible="False"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,4,12,0">
    <Button x:Name="WinMin" Style="{StaticResource Dot}" Tag="M0,5 L10,5 M0,0 M0,10" ToolTip="Minimise"/>
    <Button x:Name="WinMax" Style="{StaticResource Dot}" Tag="M0,4 L0,0 L4,0 M10,6 L10,10 L6,10" ToolTip="Maximise or restore"/>
    <Button x:Name="WinClose" Style="{StaticResource Dot}" Tag="M0,0 L10,10 M10,0 L0,10" ToolTip="Close"/>
  </StackPanel>
</Grid>
'@

function New-XamlWindow {
    param([Parameter(Mandatory)][string]$Xaml, [Windows.Window]$Owner)
    $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Expand-Xaml $Xaml))))
    if ($Owner) { $w.Owner = $Owner; $w.Icon = $Owner.Icon }
    $sized = $w.ResizeMode -ne 'NoResize'

    $chrome = New-Object Windows.Shell.WindowChrome
    $chrome.CaptionHeight = 48
    $chrome.ResizeBorderThickness = if ($sized) { New-Object Windows.Thickness 6 } else { New-Object Windows.Thickness 0 }
    $chrome.GlassFrameThickness = New-Object Windows.Thickness 0, 0, 0, 1      # keeps Windows' shadow
    $chrome.CornerRadius = New-Object Windows.CornerRadius 0
    $chrome.UseAeroCaptionButtons = $false
    [Windows.Shell.WindowChrome]::SetWindowChrome($w, $chrome)

    $frame = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Expand-Xaml $script:FrameXaml))))
    $body = $frame.FindName('Body')
    $content = $w.Content; $w.Content = $null
    $body.Content = $content
    if ($w.Tag -eq 'bare') {                                                   # the main window
        [Windows.Controls.Grid]::SetRow($body, 0); [Windows.Controls.Grid]::SetRowSpan($body, 2)
        $frame.FindName('Caption').Visibility = 'Collapsed'
    }
    $min = $frame.FindName('WinMin'); $max = $frame.FindName('WinMax')
    if ($w.Tag -ne 'bare') { $min.Visibility = 'Collapsed' }
    if (-not $sized) { $max.Visibility = 'Collapsed' }
    $min.Add_Click({ [Windows.Window]::GetWindow($this).WindowState = 'Minimized' })
    $max.Add_Click({ $win = [Windows.Window]::GetWindow($this); $win.WindowState = if ($win.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' } })
    $frame.FindName('WinClose').Add_Click({ [Windows.Window]::GetWindow($this).Close() })
    $w.Content = $frame

    $w.Add_SourceInitialized({ Set-TitleBar $this })
    # A maximised window hangs over the screen's edge by the width of its (unseen) border.
    $w.Add_StateChanged({ $this.Content.Margin = New-Object Windows.Thickness $(if ($this.WindowState -eq 'Maximized') { 7 } else { 0 }) })
    # WPF mis-measures a window sized to its content when it has its own frame, until asked again.
    if ($w.SizeToContent -ne 'Manual') { $w.Add_ContentRendered({ $this.InvalidateMeasure() }) }
    return $w
}

# Shared styles: pill buttons, round-cornered fields, slim scroll bars, tooltips.
$script:Styles = @'
    <Style x:Key="FocusRing">
      <Setter Property="Control.Template"><Setter.Value><ControlTemplate>
        <Rectangle Margin="-2" RadiusX="16" RadiusY="16" Stroke="{Accent}" StrokeThickness="2"/>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="{Ink}"/><Setter Property="Background" Value="{Chip}"/><Setter Property="BorderBrush" Value="{Chip}"/>
      <Setter Property="Padding" Value="17,8"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="B" Background="{TemplateBinding Background}" CornerRadius="17" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{Hover}"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Background" Value="{Select}"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="B" Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Accent" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="{Accent}"/><Setter Property="Foreground" Value="{AccentInk}"/><Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="B" Background="{TemplateBinding Background}" CornerRadius="17" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.88"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.7"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="B" Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="BuThumb" TargetType="Thumb">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Thumb">
        <Border x:Name="T" CornerRadius="3" Background="{ScrollThumb}"/>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="{Soft}"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="BuPage" TargetType="RepeatButton">
      <Setter Property="Focusable" Value="False"/><Setter Property="IsTabStop" Value="False"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Background" Value="Transparent"/>
      <Style.Triggers>
        <Trigger Property="Orientation" Value="Vertical">
          <Setter Property="Width" Value="12"/><Setter Property="MinWidth" Value="12"/>
          <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True" Width="6" HorizontalAlignment="Center" Margin="0,3">
                <Track.Resources><s:Double xmlns:s="clr-namespace:System;assembly=mscorlib" x:Key="{x:Static SystemParameters.VerticalScrollBarButtonHeightKey}">72</s:Double></Track.Resources>
                <Track.DecreaseRepeatButton><RepeatButton Style="{StaticResource BuPage}" Command="ScrollBar.PageUpCommand"/></Track.DecreaseRepeatButton>
                <Track.Thumb><Thumb Style="{StaticResource BuThumb}"/></Track.Thumb>
                <Track.IncreaseRepeatButton><RepeatButton Style="{StaticResource BuPage}" Command="ScrollBar.PageDownCommand"/></Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate></Setter.Value></Setter>
        </Trigger>
        <Trigger Property="Orientation" Value="Horizontal">
          <Setter Property="Height" Value="12"/><Setter Property="MinHeight" Value="12"/>
          <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" Height="6" VerticalAlignment="Center" Margin="3,0">
                <Track.DecreaseRepeatButton><RepeatButton Style="{StaticResource BuPage}" Command="ScrollBar.PageLeftCommand"/></Track.DecreaseRepeatButton>
                <Track.Thumb><Thumb Style="{StaticResource BuThumb}"/></Track.Thumb>
                <Track.IncreaseRepeatButton><RepeatButton Style="{StaticResource BuPage}" Command="ScrollBar.PageRightCommand"/></Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate></Setter.Value></Setter>
        </Trigger>
      </Style.Triggers>
    </Style>
    <Style TargetType="ToolTip">
      <Setter Property="Foreground" Value="{Page}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToolTip">
        <Border Background="{Ink}" CornerRadius="9" Padding="11,7" MaxWidth="360">
          <ContentPresenter><ContentPresenter.Resources><Style TargetType="TextBlock"><Setter Property="TextWrapping" Value="Wrap"/></Style></ContentPresenter.Resources></ContentPresenter>
        </Border>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="{Field}"/><Setter Property="Foreground" Value="{Ink}"/><Setter Property="BorderBrush" Value="{Field}"/>
      <Setter Property="CaretBrush" Value="{Ink}"/><Setter Property="SelectionBrush" Value="{Accent}"/>
      <Setter Property="Padding" Value="10,7"/><Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox">
        <Border x:Name="B" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1.5" CornerRadius="11">
          <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" Focusable="False"/>
        </Border>
        <ControlTemplate.Triggers><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="B" Property="BorderBrush" Value="{Accent}"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
'@

#region MESSAGES
