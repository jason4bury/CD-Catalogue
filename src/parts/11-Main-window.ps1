# PSScriptAnalyzer checks each file alone, so it can't see $mainXaml being used by the main script.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', 'mainXaml', Justification = 'Used by the main script')]
param()

# ---------------------------------------------------------------------------
#  Main window
# ---------------------------------------------------------------------------
$mainXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Tag="bare" Width="1280" Height="720" MinWidth="960" MinHeight="560" WindowStartupLocation="CenterScreen"
        FontFamily="Bahnschrift, Segoe UI" FontSize="13.5" Background="{Page}" Foreground="{Ink}">
  <Window.Resources>
STYLES
    <Style x:Key="PillField" TargetType="TextBox" BasedOn="{StaticResource {x:Type TextBox}}">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Padding" Value="10,9"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox">
        <Border Background="{TemplateBinding Background}"><ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center" Focusable="False"/></Border>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Rail" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Foreground" Value="{RailInk}"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Margin" Value="0,1"/><Setter Property="Padding" Value="14,7"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="B" Background="{TemplateBinding Background}" CornerRadius="16" Padding="{TemplateBinding Padding}">
          <StackPanel Orientation="Horizontal">
            <Path x:Name="P" Data="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Stroke="{RailMark}" StrokeThickness="1.6"
                  StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="16" Height="16" Stretch="Uniform" VerticalAlignment="Center"/>
            <ContentPresenter Margin="12,0,0,0" VerticalAlignment="Center"/>
          </StackPanel>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{RailHover}"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.7"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="RailView" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{RailInk}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,1"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Border x:Name="B" Background="Transparent" CornerRadius="16" Padding="14,7">
          <StackPanel Orientation="Horizontal">
            <Path x:Name="P" Data="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Stroke="{RailMark}" StrokeThickness="1.6"
                  StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="16" Height="16" Stretch="Uniform" VerticalAlignment="Center"/>
            <ContentPresenter x:Name="C" Margin="12,0,0,0" VerticalAlignment="Center"/>
          </StackPanel>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="{RailHover}"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="B" Property="Background" Value="{RailMark}"/><Setter TargetName="P" Property="Stroke" Value="{Rail}"/>
            <Setter TargetName="C" Property="TextElement.Foreground" Value="{Rail}"/>
          </Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>

    <Style x:Key="WallTile" TargetType="ListBoxItem">
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="T" CornerRadius="16" Padding="8" Margin="2" Background="Transparent">
          <DockPanel>
            <StackPanel DockPanel.Dock="Bottom" Height="38" Margin="3,5,3,0">
              <TextBlock Text="{Binding Title}" FontSize="14" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
              <TextBlock Text="{Binding Artist}" FontSize="12" Foreground="{Soft}" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
            </StackPanel>
            <Grid>
              <Border CornerRadius="10" Background="{Sleeve}">
                <Viewbox Margin="26">
                  <Grid Width="100" Height="100">
                    <Ellipse Fill="{Disc}"/><Ellipse Width="36" Height="36" Fill="{Sleeve}" Opacity="0.7"/><Ellipse Width="13" Height="13" Fill="{Sleeve}"/>
                  </Grid>
                </Viewbox>
              </Border>
              <Border CornerRadius="10">
                <Border.Background><ImageBrush ImageSource="{Binding Thumb, IsAsync=True}" Stretch="UniformToFill"/></Border.Background>
              </Border>
              <Border x:Name="Src" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,7,7,0" CornerRadius="8" Padding="7,1,7,2"
                      Background="#0C6663" BorderBrush="#40FFFFFF" BorderThickness="1" ToolTip="Details from MusicBrainz">
                <TextBlock x:Name="SrcText" Text="MB" FontSize="11" FontWeight="SemiBold" Foreground="#FFFFFF"/>
              </Border>
            </Grid>
          </DockPanel>
        </Border>
        <ControlTemplate.Triggers>
          <DataTrigger Binding="{Binding FromMb}" Value="False">
            <Setter TargetName="Src" Property="Background" Value="#F4B740"/><Setter TargetName="Src" Property="ToolTip" Value="Entered by hand"/>
            <Setter TargetName="SrcText" Property="Text" Value="Hand"/><Setter TargetName="SrcText" Property="Foreground" Value="#2A2210"/>
          </DataTrigger>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="{Hover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="T" Property="Background" Value="{Select}"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="DiscoTile" TargetType="ListBoxItem">
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="T" CornerRadius="16" Padding="8" Margin="2" Background="Transparent">
          <DockPanel>
            <StackPanel DockPanel.Dock="Bottom" Height="38" Margin="3,5,3,0">
              <TextBlock Text="{Binding Title}" FontSize="14" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
              <TextBlock Text="{Binding YearText}" FontSize="12" Foreground="{Soft}" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
            </StackPanel>
            <Grid>
              <Border CornerRadius="10" Background="{Sleeve}">
                <Viewbox Margin="26">
                  <Grid Width="100" Height="100">
                    <Ellipse Fill="{Disc}"/><Ellipse Width="36" Height="36" Fill="{Sleeve}" Opacity="0.7"/><Ellipse Width="13" Height="13" Fill="{Sleeve}"/>
                  </Grid>
                </Viewbox>
              </Border>
              <Border CornerRadius="10">
                <Border.Background><ImageBrush ImageSource="{Binding Thumb, IsAsync=True}" Stretch="UniformToFill"/></Border.Background>
              </Border>
              <Border x:Name="Src" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,7,7,0" CornerRadius="8" Padding="7,1,7,2"
                      Background="#0C6663" BorderBrush="#40FFFFFF" BorderThickness="1" ToolTip="Details from MusicBrainz">
                <TextBlock x:Name="SrcText" Text="MB" FontSize="11" FontWeight="SemiBold" Foreground="#FFFFFF"/>
              </Border>
            </Grid>
          </DockPanel>
        </Border>
        <ControlTemplate.Triggers>
          <DataTrigger Binding="{Binding FromMb}" Value="False">
            <Setter TargetName="Src" Property="Background" Value="#F4B740"/><Setter TargetName="Src" Property="ToolTip" Value="Entered by hand"/>
            <Setter TargetName="SrcText" Property="Text" Value="Hand"/><Setter TargetName="SrcText" Property="Foreground" Value="#2A2210"/>
          </DataTrigger>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="{Hover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="T" Property="Background" Value="{Select}"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="ArtistRow" TargetType="ListBoxItem">
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="T" CornerRadius="12" Padding="12,7" Margin="0,1" Background="Transparent">
          <StackPanel>
            <TextBlock Text="{Binding Name}" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
            <TextBlock Text="{Binding Meta}" FontSize="12" Foreground="{Soft}" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
          </StackPanel>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="{Hover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="T" Property="Background" Value="{Select}"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>

    <Style x:Key="Cell" TargetType="TextBlock"><Setter Property="TextTrimming" Value="CharacterEllipsis"/></Style>
    <Style x:Key="AlbumCell" TargetType="TextBlock"><Setter Property="TextTrimming" Value="CharacterEllipsis"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
    <Style x:Key="Grip" TargetType="Thumb">
      <Setter Property="Width" Value="7"/><Setter Property="Cursor" Value="SizeWE"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Thumb"><Border Background="Transparent"/></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="DataGridColumnHeader">
      <Setter Property="Foreground" Value="{Soft}"/><Setter Property="FontSize" Value="12"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="DataGridColumnHeader">
        <Grid Background="Transparent">
          <StackPanel Orientation="Horizontal" Margin="8,8,8,10">
            <ContentPresenter/>
            <Path x:Name="Arrow" Data="M0,4 L4,0 L8,4" Stroke="{Accent}" StrokeThickness="1.5" Margin="6,0,0,0" VerticalAlignment="Center" Visibility="Collapsed"/>
          </StackPanel>
          <Thumb x:Name="PART_RightHeaderGripper" HorizontalAlignment="Right" Style="{StaticResource Grip}"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="SortDirection" Value="Ascending"><Setter TargetName="Arrow" Property="Visibility" Value="Visible"/></Trigger>
          <Trigger Property="SortDirection" Value="Descending"><Setter TargetName="Arrow" Property="Visibility" Value="Visible"/><Setter TargetName="Arrow" Property="Data" Value="M0,0 L4,4 L8,0"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="DataGridRow">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{Ink}"/>
      <Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{Hover}"/></Trigger></Style.Triggers>
    </Style>
    <Style TargetType="DataGridCell">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Padding" Value="8,5"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="DataGridCell">
        <Border Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}"><ContentPresenter VerticalAlignment="Center"/></Border>
      </ControlTemplate></Setter.Value></Setter>
      <Style.Triggers><Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="{Select}"/><Setter Property="Foreground" Value="{Ink}"/></Trigger></Style.Triggers>
    </Style>

    <Style TargetType="ProgressBar">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar">
        <Grid ClipToBounds="True">
          <Border x:Name="Run" Width="180" HorizontalAlignment="Left" CornerRadius="2" Background="{Accent}">
            <Border.RenderTransform><TranslateTransform X="-180"/></Border.RenderTransform>
          </Border>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsVisible" Value="True">
            <Trigger.EnterActions><BeginStoryboard x:Name="Go"><Storyboard RepeatBehavior="Forever">
              <DoubleAnimation Storyboard.TargetName="Run" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)" From="-180" To="1000" Duration="0:0:1.8"/>
            </Storyboard></BeginStoryboard></Trigger.EnterActions>
            <Trigger.ExitActions><StopStoryboard BeginStoryboardName="Go"/></Trigger.ExitActions>
          </Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>

  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="208"/><ColumnDefinition/></Grid.ColumnDefinitions>

    <Border Background="{Rail}" Padding="14,22,14,16">
      <DockPanel LastChildFill="False">
        <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="8,0,0,22">
          <Grid Width="44" Height="44">
            <Ellipse Fill="{RailMark}"/>
            <Ellipse Width="34" Height="34" Stroke="{Rail}" StrokeThickness="1" Opacity="0.45"/>
            <Ellipse Width="24" Height="24" Stroke="{Rail}" StrokeThickness="1" Opacity="0.45"/>
            <Ellipse Width="11" Height="11" Fill="{Rail}"/>
          </Grid>
          <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
            <TextBlock Text="CD" FontSize="20" FontWeight="Bold" Foreground="{RailMark}"/>
            <TextBlock Text="Catalogue" FontSize="18" Foreground="{RailInk}" Margin="0,-3,0,0"/>
          </StackPanel>
        </StackPanel>
        <StackPanel DockPanel.Dock="Top">
          <RadioButton x:Name="ViewCovers" GroupName="View" Style="{StaticResource RailView}" Content="Covers" IsChecked="True"
                       Tag="M0,0 H7 V7 H0 Z M9,0 H16 V7 H9 Z M0,9 H7 V16 H0 Z M9,9 H16 V16 H9 Z" ToolTip="Your CDs as a wall of covers"/>
          <RadioButton x:Name="ViewList" GroupName="View" Style="{StaticResource RailView}" Content="List"
                       Tag="M0,1 H1 M5,1 H16 M0,8 H1 M5,8 H16 M0,15 H1 M5,15 H16" ToolTip="Your CDs as a list: click a heading to sort"/>
          <RadioButton x:Name="ViewArtists" GroupName="View" Style="{StaticResource RailView}" Content="Artists"
                       Tag="M8,4 A3,3 0 1 1 2,4 A3,3 0 1 1 8,4 M0,16 C0,9 10,9 10,16 M12,3 H16 M12,8 H16 M12,13 H16"
                       ToolTip="Your CDs by artist: pick an artist to see all their albums together, in year order"/>
          <Border Height="1" Background="{RailHover}" Margin="10,12"/>
          <Button x:Name="BtnAdd" Style="{StaticResource Rail}" Content="Add by hand" Tag="M8,0 V16 M0,8 H16" ToolTip="Add a CD by hand (one with no barcode)"/>
          <Button x:Name="BtnLookup" Style="{StaticResource Rail}" Content="Look up online" Tag="M13,6.5 A6.5,6.5 0 1 1 0,6.5 A6.5,6.5 0 1 1 13,6.5 M11,11 L16,16" ToolTip="Fill in missing details and covers for CDs added by hand"/>
          <Button x:Name="BtnCsv" Style="{StaticResource Rail}" Content="Export CSV" Tag="M0,0 H16 V16 H0 Z M0,5.5 H16 M0,10.5 H16 M6,0 V16" ToolTip="Save your CDs (or what your search found) as a CSV file for Excel and other spreadsheets"/>
          <Button x:Name="BtnReport" Style="{StaticResource Rail}" Content="HTML report" Tag="M8,11 V0 M4,4 L8,0 L12,4 M0,9 V16 H16 V9" ToolTip="Save your CDs (or what your search found) as a web page with the covers, to open, print or share"/>
          <Button x:Name="BtnPick" Style="{StaticResource Rail}" Content="Pick for me" Tag="M1,1 H15 V15 H1 Z M5,5 V5.1 M11,5 V5.1 M8,8 V8.1 M5,11 V11.1 M11,11 V11.1" ToolTip="Can't decide what to play? Picks a CD at random from the ones shown (search first to pick from one place, genre or decade)"/>
          <Button x:Name="BtnStats" Style="{StaticResource Rail}" Content="Stats" Tag="M0,16 H16 M2,16 V9 M6,16 V3 M10,16 V7 M14,16 V11" ToolTip="Your collection in numbers: decades, top artists, labels and genres"/>
          <Button x:Name="BtnBackup" Style="{StaticResource Rail}" Content="Backup" Tag="M2,0 H11 L14,3 V16 H2 Z M5,0 V5 H10 V0 M5,10 H11 M5,13 H11" ToolTip="Back up your whole catalogue to one file, or restore a backup"/>
          <Button x:Name="BtnCollection" Style="{StaticResource Rail}" Content="MB collection" Tag="M2,0 H14 V16 L8,11 L2,16 Z" ToolTip="Send your CDs to a collection in your MusicBrainz account"/>
        </StackPanel>
        <StackPanel DockPanel.Dock="Bottom">
          <Button x:Name="BtnLook" Style="{StaticResource Rail}" Tag="M16,8 A8,8 0 1 1 0,8 A8,8 0 1 1 16,8 M8,0 V16 M10,4 H14 M10,8 H16 M10,12 H14"/>
          <Button x:Name="BtnHelp" Style="{StaticResource Rail}" Content="Help" Tag="M16,8 A8,8 0 1 1 0,8 A8,8 0 1 1 16,8 M5.5,6 C5.5,2.5 10.5,2.5 10.5,6 C10.5,8 8,8 8,10 M8,12.8 V13"/>
          <Button x:Name="BtnAbout" Style="{StaticResource Rail}" Content="About" Tag="M16,8 A8,8 0 1 1 0,8 A8,8 0 1 1 16,8 M8,7 V12 M8,4 V4.2"/>
        </StackPanel>
      </DockPanel>
    </Border>

    <DockPanel Grid.Column="1" Margin="24,0,18,0">
      <DockPanel DockPanel.Dock="Top" Margin="0,20,130,0" MinHeight="52">
        <StackPanel x:Name="Key" DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0,0,0">
          <Button x:Name="KeyMb" Padding="8,5,12,5" ToolTip="Details from MusicBrainz (scanned or looked up). Click to show only these; click again to show all.">
            <StackPanel Orientation="Horizontal">
              <Border CornerRadius="8" Padding="7,1,7,2" Background="#0C6663" VerticalAlignment="Center"><TextBlock Text="MB" FontSize="11" FontWeight="SemiBold" Foreground="#FFFFFF"/></Border>
              <TextBlock x:Name="KeyMbText" Text="from MusicBrainz" Margin="7,0,0,0" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="KeyHand" Padding="8,5,12,5" Margin="0" ToolTip="Entered by hand (added by hand, or not found in MusicBrainz and filled in). Click to show only these; click again to show all.">
            <StackPanel Orientation="Horizontal">
              <Border CornerRadius="8" Padding="7,1,7,2" Background="#F4B740" VerticalAlignment="Center"><TextBlock Text="Hand" FontSize="11" FontWeight="SemiBold" Foreground="#2A2210"/></Border>
              <TextBlock x:Name="KeyHandText" Text="entered by hand" Margin="7,0,0,0" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
        </StackPanel>
        <StackPanel VerticalAlignment="Center">
          <TextBlock x:Name="TxtSummary" FontSize="28" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
          <TextBlock x:Name="TxtTotals" Foreground="{Soft}" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
      </DockPanel>

      <Grid DockPanel.Dock="Top" Margin="0,14,0,14">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="14"/><ColumnDefinition Width="300"/></Grid.ColumnDefinitions>
        <Border Background="{Card}" CornerRadius="24" Padding="17,6,6,6">
          <DockPanel>
            <Path DockPanel.Dock="Left" Width="26" Height="20" VerticalAlignment="Center" Margin="0,0,11,0" Stroke="{Ink}" StrokeThickness="1.8"
                  Data="M1,0 V20 M5,0 V20 M8,0 V20 M13,0 V20 M16,0 V20 M19,0 V20 M25,0 V20"/>
            <Button x:Name="BtnScan" DockPanel.Dock="Right" Content="Add CD" Style="{StaticResource Accent}" Margin="8,0,0,0" MinWidth="86"/>
            <Button x:Name="BtnDisc" DockPanel.Dock="Right" Content="Read CD" Margin="8,0,0,0" Padding="13,7"
                    ToolTip="Look up the CD in this PC's drive by its track layout (MusicBrainz Disc ID): no barcode needed"/>
            <Button x:Name="BtnBatch" DockPanel.Dock="Right" Content="Scan several" Margin="8,0,0,0" Padding="13,7"
                    ToolTip="Scan a pile of CDs first, then press Search to look them all up, one after another"/>
            <Grid>
              <TextBlock x:Name="TxtScanNote" Text="Scan or type a barcode" FontSize="15" Foreground="{Soft}" VerticalAlignment="Center" Margin="14,0,0,0" TextTrimming="CharacterEllipsis" IsHitTestVisible="False"/>
              <TextBox x:Name="TxtBarcode" FontSize="16" Style="{StaticResource PillField}"
                       ToolTip="Scan the barcode on the back of the CD, or type the number and press Enter. Scan as many as you like."/>
            </Grid>
          </DockPanel>
        </Border>
        <Border Grid.Column="2" Background="{Card}" CornerRadius="24" Padding="17,6,8,6">
          <DockPanel>
            <Path DockPanel.Dock="Left" Width="16" Height="16" Stretch="Uniform" VerticalAlignment="Center" Margin="0,0,6,0" Stroke="{Soft}" StrokeThickness="1.6"
                  Data="M13,6.5 A6.5,6.5 0 1 1 0,6.5 A6.5,6.5 0 1 1 13,6.5 M11,11 L16,16"/>
            <Button x:Name="BtnField" DockPanel.Dock="Right" Content="All" Padding="12,5" Margin="6,0,0,0" VerticalAlignment="Center"
                    ToolTip="Search everything, or only the artist, album, year, label, genre, barcode or notes"/>
            <Grid>
              <TextBlock x:Name="TxtHint" Text="Search your CDs" Foreground="{Soft}" Margin="14,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
              <TextBox x:Name="TxtSearch" Style="{StaticResource PillField}" ToolTip="Type part of a name, or pick what to search with the button. You can also type artist: album: year: label: genre: barcode: or notes:, for example  year:1990-1999 label:attic"/>
            </Grid>
          </DockPanel>
        </Border>
      </Grid>

      <Grid DockPanel.Dock="Bottom" MinHeight="42">
        <TextBlock x:Name="TxtStatus" VerticalAlignment="Center" TextWrapping="Wrap" Foreground="{Soft}" Margin="4,6"/>
        <ProgressBar x:Name="Progress" Height="3" VerticalAlignment="Top" Visibility="Hidden" IsIndeterminate="True"/>
      </Grid>

      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <ListBox x:Name="Wall" Background="Transparent" BorderThickness="0" Padding="0" Foreground="{Ink}" IsSynchronizedWithCurrentItem="False"
                 ItemContainerStyle="{StaticResource WallTile}" ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.CanContentScroll="True">
          <ListBox.Template><ControlTemplate TargetType="ListBox">
            <ScrollViewer Focusable="False" CanContentScroll="True" HorizontalScrollBarVisibility="Disabled" VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
          </ControlTemplate></ListBox.Template>
        </ListBox>
        <Border x:Name="ListCard" Background="{Card}" CornerRadius="20" Padding="10,8" Visibility="Collapsed">
          <DataGrid x:Name="Grid" AutoGenerateColumns="False" IsReadOnly="True" SelectionMode="Single" HeadersVisibility="Column" RowHeaderWidth="0"
                    Background="Transparent" RowBackground="Transparent" Foreground="{Ink}" BorderThickness="0" IsSynchronizedWithCurrentItem="False"
                    GridLinesVisibility="None" CanUserResizeRows="False"
                    EnableRowVirtualization="True" VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.VirtualizationMode="Recycling">
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="" Width="54" CanUserSort="False">
                <DataGridTemplateColumn.CellTemplate><DataTemplate>
                  <Grid Width="38" Height="38">
                    <Border CornerRadius="7" Background="{Sleeve}"/>
                    <Border CornerRadius="7"><Border.Background><ImageBrush ImageSource="{Binding Thumb, IsAsync=True}" Stretch="UniformToFill"/></Border.Background></Border>
                  </Grid>
                </DataTemplate></DataGridTemplateColumn.CellTemplate>
              </DataGridTemplateColumn>
              <DataGridTemplateColumn Header="From" Width="70" SortMemberPath="Source" CanUserSort="True">
                <DataGridTemplateColumn.CellTemplate><DataTemplate>
                  <Border x:Name="Src" HorizontalAlignment="Left" VerticalAlignment="Center" CornerRadius="8" Padding="7,1,7,2" Background="#0C6663" ToolTip="Details from MusicBrainz">
                    <TextBlock x:Name="SrcText" Text="MB" FontSize="11" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                  </Border>
                  <DataTemplate.Triggers>
                    <DataTrigger Binding="{Binding FromMb}" Value="False">
                      <Setter TargetName="Src" Property="Background" Value="#F4B740"/><Setter TargetName="Src" Property="ToolTip" Value="Entered by hand"/>
                      <Setter TargetName="SrcText" Property="Text" Value="Hand"/><Setter TargetName="SrcText" Property="Foreground" Value="#2A2210"/>
                    </DataTrigger>
                  </DataTemplate.Triggers>
                </DataTemplate></DataGridTemplateColumn.CellTemplate>
              </DataGridTemplateColumn>
              <DataGridTextColumn Header="Album" Width="2*" MinWidth="80" Binding="{Binding Title}" ElementStyle="{StaticResource AlbumCell}" SortMemberPath="Album"/>
              <DataGridTextColumn Header="Artist" Width="1.5*" MinWidth="70" Binding="{Binding Artist}" ElementStyle="{StaticResource Cell}"/>
              <DataGridTextColumn Header="Year" Width="58" Binding="{Binding Year}"/>
              <DataGridTextColumn Header="Label" Width="1.1*" MinWidth="50" Binding="{Binding Label}" ElementStyle="{StaticResource Cell}"/>
              <DataGridTextColumn Header="Kept" Width="0.8*" MinWidth="50" Binding="{Binding Shelf}" ElementStyle="{StaticResource Cell}"/>
              <DataGridTextColumn Header="Tracks" Width="64" Binding="{Binding Tracks}"/>
              <DataGridTextColumn Header="Barcode" Width="118" Binding="{Binding Barcode}"/>
            </DataGrid.Columns>
          </DataGrid>
        </Border>

        <Grid x:Name="ArtistCard" Visibility="Collapsed">
          <Grid.ColumnDefinitions><ColumnDefinition Width="2*" MinWidth="160" MaxWidth="270"/><ColumnDefinition Width="5*"/></Grid.ColumnDefinitions>
          <Border Background="{Card}" CornerRadius="20" Padding="6,10">
            <DockPanel>
              <TextBlock x:Name="ArtCount" DockPanel.Dock="Top" Foreground="{Soft}" FontSize="12" Margin="12,0,0,6"/>
              <ListBox x:Name="ArtistList" Background="Transparent" BorderThickness="0" Foreground="{Ink}" ItemContainerStyle="{StaticResource ArtistRow}"
                       ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.VirtualizationMode="Recycling">
                <ListBox.Template><ControlTemplate TargetType="ListBox">
                  <ScrollViewer Focusable="False" CanContentScroll="True" HorizontalScrollBarVisibility="Disabled" VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
                </ControlTemplate></ListBox.Template>
              </ListBox>
            </DockPanel>
          </Border>
          <DockPanel Grid.Column="1" Margin="14,0,0,0">
            <DockPanel DockPanel.Dock="Top" Margin="10,0,0,8">
              <Button x:Name="BtnGaps" DockPanel.Dock="Right" Content="What's missing?" VerticalAlignment="Center" Padding="14,7" Margin="12,0,0,0" Visibility="Collapsed"
                      ToolTip="This artist's studio albums on MusicBrainz, with the ones you have marked"/>
              <StackPanel>
                <TextBlock x:Name="ArtName" FontSize="24" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
                <TextBlock x:Name="ArtMeta" Foreground="{Soft}" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
              </StackPanel>
            </DockPanel>
            <ListBox x:Name="Disco" Background="Transparent" BorderThickness="0" Padding="0" Foreground="{Ink}" IsSynchronizedWithCurrentItem="False"
                 ItemContainerStyle="{StaticResource DiscoTile}" ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.CanContentScroll="True">
          <ListBox.Template><ControlTemplate TargetType="ListBox">
            <ScrollViewer Focusable="False" CanContentScroll="True" HorizontalScrollBarVisibility="Disabled" VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
          </ControlTemplate></ListBox.Template>
        </ListBox>
          </DockPanel>
        </Grid>

        <StackPanel x:Name="Empty" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Collapsed">
          <Grid Width="248" Height="184">
            <Grid Width="172" Height="172" HorizontalAlignment="Right">
              <Ellipse Fill="{Disc}"/>
              <Ellipse Width="150" Height="150" Stroke="{Page}" StrokeThickness="1" Opacity="0.4"/>
              <Ellipse Width="126" Height="126" Stroke="{Page}" StrokeThickness="1" Opacity="0.4"/>
              <Ellipse Width="64" Height="64" Fill="{RailMark}"/><Ellipse Width="22" Height="22" Fill="{Page}"/>
            </Grid>
            <Border Width="178" Height="178" CornerRadius="14" Background="{Rail}" HorizontalAlignment="Left">
              <Path Width="86" Height="54" Stroke="{RailMark}" StrokeThickness="4"
                    Data="M2,0 V54 M12,0 V54 M20,0 V54 M34,0 V54 M42,0 V54 M50,0 V54 M64,0 V54 M72,0 V54 M84,0 V54"/>
            </Border>
          </Grid>
          <TextBlock x:Name="EmptyTitle" FontSize="23" FontWeight="SemiBold" HorizontalAlignment="Center" Margin="0,22,0,0"/>
          <TextBlock x:Name="EmptyText" Foreground="{Soft}" MaxWidth="390" TextWrapping="Wrap" TextAlignment="Center" Margin="0,6,0,0"/>
        </StackPanel>

        <Border x:Name="Details" Grid.Column="1" Width="300" Margin="14,0,0,0" Background="{Card}" CornerRadius="24" Padding="18,16,18,14" VerticalAlignment="Bottom">
          <DockPanel>
            <Grid DockPanel.Dock="Bottom" Margin="0,8,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
              <Button x:Name="BtnEdit" Content="Edit" Padding="13,7" Margin="0,0,6,0" IsEnabled="False"/>
              <Button x:Name="BtnRemove" Grid.Column="1" Content="Remove" Padding="13,7" Margin="0,0,6,0" IsEnabled="False"/>
              <Button x:Name="BtnMb" Grid.Column="2" Content="MusicBrainz" Padding="4,7" Margin="0" IsEnabled="False" ToolTip="Open its page on musicbrainz.org"/>
            </Grid>
            <Button x:Name="BtnInfo" DockPanel.Dock="Bottom" Content="More about the CD and artist" Style="{StaticResource Accent}" Margin="0,10,0,0" IsEnabled="False"
                    ToolTip="The track listing, the album and the artist, from MusicBrainz and Wikipedia"/>
            <Button x:Name="BtnVersions" DockPanel.Dock="Bottom" Content="Choose the version" Margin="0,10,0,0" IsEnabled="False"
                    ToolTip="MusicBrainz can have several versions (pressings) with the same barcode: see them all and pick yours"/>
            <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
              <StackPanel>
                <Viewbox MaxHeight="210" HorizontalAlignment="Left">
                  <Grid Width="318" Height="200">   <!-- the disc slides out far enough to show its hole -->
                    <Grid Width="186" Height="186" HorizontalAlignment="Right">
                      <Ellipse x:Name="DDisc" Fill="{Disc}"/>
                      <Ellipse Width="178" Height="178" Stroke="{Card}" StrokeThickness="1" Opacity="0.5"/>
                      <Ellipse x:Name="DHub" Width="54" Height="54" Fill="{Card}" Opacity="0.65"/><Ellipse x:Name="DHole" Width="22" Height="22" Fill="{Card}"/>
                    </Grid>
                    <Border Width="200" Height="200" CornerRadius="12" Background="{Sleeve}" HorizontalAlignment="Left">
                      <Grid>
                        <TextBlock x:Name="DNoCover" Text="Pick a CD" Foreground="{Soft}" HorizontalAlignment="Center" VerticalAlignment="Center" TextWrapping="Wrap" TextAlignment="Center" Margin="22"/>
                        <Border x:Name="DCover" CornerRadius="12"/>
                      </Grid>
                    </Border>
                  </Grid>
                </Viewbox>
                <TextBlock x:Name="DAlbum" FontSize="22" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,14,0,0"/>
                <TextBlock x:Name="DArtist" FontSize="15" Foreground="{Accent}" TextWrapping="Wrap" Margin="0,3,0,0"/>
                <TextBlock x:Name="DMeta" Foreground="{Soft}" TextWrapping="Wrap" LineHeight="19" Margin="0,8,0,0"/>
                <TextBlock x:Name="DNotes" TextWrapping="Wrap" Margin="0,8,0,0"/>
              </StackPanel>
            </ScrollViewer>
          </DockPanel>
        </Border>
      </Grid>
    </DockPanel>
  </Grid>
</Window>
'@.Replace('STYLES', $script:Styles)

function Set-Status([string]$Text, [string]$Tone = 'Soft') {
    $script:UI.TxtStatus.Text = $Text
    $script:UI.TxtStatus.Foreground = Get-Brush $Tone
}

function Invoke-Safely([scriptblock]$Action) {
    try { & $Action }
    catch { Write-AppLog "Error: $($_.Exception.Message)"; [void](Show-AppMessage "Something went wrong:`n$($_.Exception.Message)`n`nDetails are in $script:LogPath") }
}

function Update-Summary {
    $all = @($script:Items)
    $ui = $script:UI
    $artists = @($all | Where-Object Artist | Select-Object -ExpandProperty Artist -Unique).Count
    $fromMb = @($all | Where-Object { $_.FromMb }).Count
    $ui.KeyMbText.Text = "from MusicBrainz ($fromMb)"
    $ui.KeyHandText.Text = "entered by hand ($($all.Count - $fromMb))"
    $ui.Key.Visibility = if ($all.Count) { 'Visible' } else { 'Collapsed' }
    $ui.TxtSummary.Text = if ($all.Count) { "$($all.Count) CD$(if ($all.Count -ne 1) { 's' }) by $artists artist$(if ($artists -ne 1) { 's' })" } else { 'Your collection' }
    if ($all.Count) {
        $notFound = @($all | Where-Object { -not $_.Album }).Count
        $noCover = @($all | Where-Object { -not $_.Shown }).Count
        $years = @($all | Where-Object { $_.Year -match '^\d{4}$' } | ForEach-Object { [int]$_.Year })
        $m = $years | Measure-Object -Minimum -Maximum
        $span = if (-not $years.Count) { '' } elseif ($m.Minimum -eq $m.Maximum) { "from $($m.Minimum)" } else { "from $($m.Minimum) to $($m.Maximum)" }
        $ui.TxtTotals.Text = (@($span, $(if ($notFound) { "$notFound not found in MusicBrainz" }), $(if ($noCover) { "$noCover with no cover" })) | Where-Object { $_ }) -join '  ·  '
    } else { $ui.TxtTotals.Text = '' }
    Update-Shelf
}

function Update-Shelf {
    <# Covers or list, or the empty picture when there are no CDs (or none match the search). #>
    $ui = $script:UI
    $none = -not $script:Items.Count
    $shown = if ($none) { 0 } else { @([Windows.Data.CollectionViewSource]::GetDefaultView($script:Items)).Count }
    $mode = if ($script:Settings.View -in 'List', 'Artists') { $script:Settings.View } else { 'Covers' }
    $ui.Wall.Visibility = if ($shown -and $mode -eq 'Covers') { 'Visible' } else { 'Collapsed' }
    $ui.ListCard.Visibility = if ($shown -and $mode -eq 'List') { 'Visible' } else { 'Collapsed' }
    $ui.ArtistCard.Visibility = if ($shown -and $mode -eq 'Artists') { 'Visible' } else { 'Collapsed' }
    $ui.Details.Visibility = if ($none) { 'Collapsed' } else { 'Visible' }
    $ui.Empty.Visibility = if ($shown) { 'Collapsed' } else { 'Visible' }
    $ui.EmptyTitle.Text = if ($none) { 'Start your wall of CDs' } else { 'Nothing matches' }
    $ui.EmptyText.Text = if ($none) { "Scan the barcode on the back of a CD and its cover lands here. No barcode? Use Add by hand." } else { 'Try part of the artist, album, label or barcode.' }
    if ($shown -and $mode -eq 'Artists') { Update-Artists }
}

