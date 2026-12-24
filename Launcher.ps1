# Game launcher: one window for every build listed in builds.json.
# Play, check GitHub for new releases, update (with checksum, Defender scan and backup), and add new
# builds from any GitHub repository. Started by the desktop shortcut or Launcher.cmd.
param([switch]$SelfTest, [string]$Snapshot, [string]$Select, [int]$Tab = 0)   # -Snapshot x.png: render the window to an image and exit
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
# A copy unzipped from a download has every file marked "from the internet", and .NET then refuses to load the
# WebView2 DLLs. Clear that mark on the launcher's own files (lib\ and the launcher itself) only.
try { Get-ChildItem (Join-Path $PSScriptRoot 'lib') -Recurse -File | Unblock-File; Unblock-File $PSCommandPath } catch { }
. (Join-Path $PSScriptRoot 'lib\Common.ps1')
$updateScript = Join-Path $PSScriptRoot 'lib\Update-Build.ps1'

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Dre&apos;s Launcher" Width="1280" Height="800" MinWidth="1060" MinHeight="640"
        Background="#0D1210" Foreground="#E3E9E1" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" WindowStartupLocation="CenterScreen">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="54" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#6E9F5E"/>
    <SolidColorBrush x:Key="Card" Color="#141C17"/>
    <SolidColorBrush x:Key="Line" Color="#243029"/>
    <SolidColorBrush x:Key="Muted" Color="#93A197"/>

    <Style TargetType="Button">
      <Setter Property="Background" Value="#1D2722"/><Setter Property="Foreground" Value="#E3E9E1"/>
      <Setter Property="BorderBrush" Value="#2E3B33"/><Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="14,8"/><Setter Property="Margin" Value="0,0,8,8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="HorizontalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
              <Grid>
                <Border Name="Hover" Background="#FFFFFF" Opacity="0" CornerRadius="8"/>
                <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Hover" Property="Opacity" Value="0.07"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Hover" Property="Opacity" Value="0.14"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="#6E9F5E"/><Setter Property="BorderBrush" Value="#6E9F5E"/>
      <Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Foreground" Value="White"/>
    </Style>
    <Style x:Key="Ghost" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="#33000000"/><Setter Property="BorderBrush" Value="#30FFFFFF"/><Setter Property="Padding" Value="12,6"/>
    </Style>
    <Style x:Key="MenuRow" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Margin" Value="0"/>
      <Setter Property="Padding" Value="12,8"/><Setter Property="HorizontalContentAlignment" Value="Left"/><Setter Property="HorizontalAlignment" Value="Stretch"/>
    </Style>
    <Style x:Key="Seg" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#E3E9E1"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border Name="Bd" Background="Transparent" CornerRadius="7" Padding="18,8" Margin="3">
              <ContentPresenter HorizontalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="Bd" Property="Background" Value="#6E9F5E"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#101612"/><Setter Property="Foreground" Value="#E3E9E1"/><Setter Property="BorderBrush" Value="#243029"/>
    </Style>
    <Style TargetType="CheckBox"><Setter Property="Foreground" Value="#E3E9E1"/></Style>

    <!-- Dark dropdowns (the Settings tab and Find mods) -->
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="#E3E9E1"/><Setter Property="Cursor" Value="Hand"/><Setter Property="MinHeight" Value="30"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border Name="B" Background="#1D2722" BorderBrush="#2E3B33" BorderThickness="1" CornerRadius="7">
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,11,0" Data="M0,0 L4,4 L8,0" Stroke="#93A197" StrokeThickness="1.5"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="BorderBrush" Value="#6E9F5E"/></Trigger>
                      <Trigger Property="IsChecked" Value="True"><Setter TargetName="B" Property="BorderBrush" Value="#6E9F5E"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter IsHitTestVisible="False" Margin="11,4,30,4" VerticalAlignment="Center"
                                Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
              <Popup Name="PART_Popup" IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border Background="#162019" BorderBrush="#2E3B33" BorderThickness="1" CornerRadius="7" Margin="0,3,0,0" Padding="3"
                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}" MaxHeight="340">
                  <ScrollViewer><ItemsPresenter/></ScrollViewer>
                </Border>
              </Popup>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="#E3E9E1"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border Name="Bd" Padding="10,5" CornerRadius="5" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Bd" Property="Background" Value="#1D2722"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="Bd" Property="Background" Value="#2A3C2C"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TabControl">
      <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Padding" Value="0"/>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Foreground" Value="#93A197"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabItem">
            <Border Name="Bd" Padding="16,9" Margin="0,0,4,0" Background="Transparent" BorderThickness="0,0,0,2" BorderBrush="Transparent">
              <ContentPresenter ContentSource="Header" TextElement.FontSize="14" TextElement.FontWeight="SemiBold"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#6E9F5E"/><Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#E3E9E1"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="GridViewColumnHeader">
      <Setter Property="Foreground" Value="#93A197"/><Setter Property="HorizontalContentAlignment" Value="Left"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="GridViewColumnHeader">
            <Border Background="#101612" BorderBrush="#243029" BorderThickness="0,0,0,1" Padding="8,7">
              <ContentPresenter/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ListView">
      <Setter Property="Background" Value="#101612"/><Setter Property="Foreground" Value="#E3E9E1"/><Setter Property="BorderBrush" Value="#243029"/>
    </Style>
    <Style TargetType="ListViewItem">
      <Setter Property="Foreground" Value="#E3E9E1"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListViewItem">
            <Border Name="Bd" Background="Transparent" Padding="2,6" BorderBrush="#1A231E" BorderThickness="0,0,0,1">
              <GridViewRowPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#18201B"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="Bd" Property="Background" Value="#2A3C2C"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="BuildItem" TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border Name="Bd" Background="Transparent" CornerRadius="10" Margin="0,0,0,6" Padding="10">
              <Grid>
                <Border Name="Mark" Width="3" HorizontalAlignment="Left" Margin="-10,4,0,4" CornerRadius="2" Background="#6E9F5E" Visibility="Collapsed"/>
                <ContentPresenter/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#18201B"/></Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1D2722"/><Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Scroll bars: no arrows and no white track, just a thin see-through thumb that widens and brightens
         under the mouse and turns green while dragged. Everything inline (no StaticResource), so the style
         still works when copied into the chat window and the Find mods window. -->
    <Style TargetType="ScrollBar">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Width" Value="10"/>
      <Setter Property="MinWidth" Value="10"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent" SnapsToDevicePixels="True">
              <Track Name="PART_Track" IsDirectionReversed="True">
                <Track.DecreaseRepeatButton>
                  <RepeatButton Command="ScrollBar.PageUpCommand" Focusable="False" IsTabStop="False">
                    <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
                  </RepeatButton>
                </Track.DecreaseRepeatButton>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Command="ScrollBar.PageDownCommand" Focusable="False" IsTabStop="False">
                    <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
                  </RepeatButton>
                </Track.IncreaseRepeatButton>
                <Track.Thumb>
                  <Thumb Name="Th" Margin="3.5,3">
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Border Name="T" CornerRadius="3" Background="#30FFFFFF"/>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="#5CFFFFFF"/></Trigger>
                          <Trigger Property="IsDragging" Value="True"><Setter TargetName="T" Property="Background" Value="#B386B86F"/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Th" Property="Margin" Value="2,3"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="Orientation" Value="Horizontal">
          <Setter Property="Width" Value="Auto"/>
          <Setter Property="MinWidth" Value="0"/>
          <Setter Property="Height" Value="10"/>
          <Setter Property="MinHeight" Value="10"/>
          <Setter Property="Template">
            <Setter.Value>
              <ControlTemplate TargetType="ScrollBar">
                <Grid Background="Transparent" SnapsToDevicePixels="True">
                  <Track Name="PART_Track">
                    <Track.DecreaseRepeatButton>
                      <RepeatButton Command="ScrollBar.PageLeftCommand" Focusable="False" IsTabStop="False">
                        <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
                      </RepeatButton>
                    </Track.DecreaseRepeatButton>
                    <Track.IncreaseRepeatButton>
                      <RepeatButton Command="ScrollBar.PageRightCommand" Focusable="False" IsTabStop="False">
                        <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
                      </RepeatButton>
                    </Track.IncreaseRepeatButton>
                    <Track.Thumb>
                      <Thumb Name="Th" Margin="3,3.5">
                        <Thumb.Template>
                          <ControlTemplate TargetType="Thumb">
                            <Border Name="T" CornerRadius="3" Background="#30FFFFFF"/>
                            <ControlTemplate.Triggers>
                              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="T" Property="Background" Value="#5CFFFFFF"/></Trigger>
                              <Trigger Property="IsDragging" Value="True"><Setter TargetName="T" Property="Background" Value="#B386B86F"/></Trigger>
                            </ControlTemplate.Triggers>
                          </ControlTemplate>
                        </Thumb.Template>
                      </Thumb>
                    </Track.Thumb>
                  </Track>
                </Grid>
                <ControlTemplate.Triggers>
                  <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Th" Property="Margin" Value="3,2"/></Trigger>
                </ControlTemplate.Triggers>
              </ControlTemplate>
            </Setter.Value>
          </Setter>
        </Trigger>
      </Style.Triggers>
    </Style>
    <!-- Right-click menus: dark, rounded, like the rest of the window -->
    <Style TargetType="ContextMenu">
      <Setter Property="Foreground" Value="#E3E9E1"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ContextMenu">
            <Border Background="#F2161E19" BorderBrush="#33FFFFFF" BorderThickness="1" CornerRadius="8" Padding="4">
              <StackPanel IsItemsHost="True"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="MenuItem">
      <Setter Property="Foreground" Value="#E3E9E1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="MenuItem">
            <Border Name="Bd" Background="Transparent" CornerRadius="5" Padding="12,6">
              <ContentPresenter ContentSource="Header" TextBlock.FontSize="12"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Bd" Property="Background" Value="#2A3C2C"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="#64736A"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid Name="AppRoot" Background="#0D1210">
    <Grid.RowDefinitions><RowDefinition Height="54"/><RowDefinition Height="*"/></Grid.RowDefinitions>
    <Rectangle Name="TabBarBg" Grid.Row="0">
      <Rectangle.Fill>
        <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
          <GradientStop Color="#EB080C0A" Offset="0"/><GradientStop Color="#C7080C0A" Offset="0.45"/><GradientStop Color="#8C080C0A" Offset="1"/>
        </LinearGradientBrush>
      </Rectangle.Fill>
    </Rectangle>
    <Grid Grid.Row="0" Name="TabBar">
      <StackPanel Name="TabStrip" Orientation="Horizontal" VerticalAlignment="Bottom" HorizontalAlignment="Left">
      <Grid Name="TabL" WindowChrome.IsHitTestVisibleInChrome="True" Cursor="Hand" Height="44" VerticalAlignment="Bottom" Margin="4,0,0,0" Background="Transparent">
        <Grid.ColumnDefinitions><ColumnDefinition Width="12"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="12"/></Grid.ColumnDefinitions>
        <Path Name="TabLFL" Grid.Column="0" Width="12" Height="12" VerticalAlignment="Bottom" Data="M12,0 L12,12 L0,12 A12,12 0 0 0 12,0 Z"/>
        <Border Name="TabLBody" Grid.Column="1" CornerRadius="12,12,0,0" MinWidth="220" Padding="18,0,22,0">
          <Grid>
            <Border Name="TabLLine" Height="2" VerticalAlignment="Top" Margin="10,0" CornerRadius="1">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                  <GradientStop Color="#0086B86F" Offset="0"/><GradientStop Color="#FF86B86F" Offset="0.5"/><GradientStop Color="#0086B86F" Offset="1"/>
                </LinearGradientBrush>
              </Border.Background>
            </Border>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Border Name="TabLIcon" Width="26" Height="26" CornerRadius="8" Background="#5F8F53">
                <TextBlock Text="D" FontSize="14" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <TextBlock Name="TabLText" Text="Dre&apos;s Launcher" FontSize="14.5" FontWeight="SemiBold" Margin="11,0,0,0" VerticalAlignment="Center"/>
              
            </StackPanel>
          </Grid>
        </Border>
        <Path Name="TabLFR" Grid.Column="2" Width="12" Height="12" VerticalAlignment="Bottom" Data="M0,0 L0,12 L12,12 A12,12 0 0 1 0,0 Z"/>
      </Grid>      <Grid Name="TabQ" WindowChrome.IsHitTestVisibleInChrome="True" Cursor="Hand" Height="44" VerticalAlignment="Bottom" Margin="-12,0,0,0" Background="Transparent">
        <Grid.ColumnDefinitions><ColumnDefinition Width="12"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="12"/></Grid.ColumnDefinitions>
        <Path Name="TabQFL" Grid.Column="0" Width="12" Height="12" VerticalAlignment="Bottom" Data="M12,0 L12,12 L0,12 A12,12 0 0 0 12,0 Z"/>
        <Border Name="TabQBody" Grid.Column="1" CornerRadius="12,12,0,0" MinWidth="220" Padding="18,0,22,0">
          <Grid>
            <Border Name="TabQLine" Height="2" VerticalAlignment="Top" Margin="10,0" CornerRadius="1">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                  <GradientStop Color="#0086B86F" Offset="0"/><GradientStop Color="#FF86B86F" Offset="0.5"/><GradientStop Color="#0086B86F" Offset="1"/>
                </LinearGradientBrush>
              </Border.Background>
            </Border>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Border Name="TabQIcon" Width="26" Height="26" CornerRadius="8" Background="#3E6B4F">
                <TextBlock Text="✦" FontSize="15" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <TextBlock Name="TabQText" Text="Qwen4-35B" FontSize="14.5" FontWeight="SemiBold" Margin="11,0,0,0" VerticalAlignment="Center"/>
              <Ellipse Name="TabQDot" Width="8" Height="8" Fill="#5A665E" Margin="10,1,0,0" VerticalAlignment="Center"/>
            </StackPanel>
          </Grid>
        </Border>
        <Path Name="TabQFR" Grid.Column="2" Width="12" Height="12" VerticalAlignment="Bottom" Data="M0,0 L0,12 L12,12 A12,12 0 0 1 0,0 Z"/>
      </Grid>      </StackPanel>
      <Button Name="BtnPopOut" WindowChrome.IsHitTestVisibleInChrome="True" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,4,156,0" Padding="12,5" Content="⧉  Pop out chat"
              Background="#26FFFFFF" BorderBrush="#33FFFFFF" ToolTip="Open the Qwen4 chat in its own small window"/>
      <StackPanel Name="CaptionButtons" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top" WindowChrome.IsHitTestVisibleInChrome="True">
        <StackPanel.Resources>
          <Style TargetType="Button">
            <Setter Property="Width" Value="46"/><Setter Property="Height" Value="36"/><Setter Property="Foreground" Value="#D2DCD1"/>
            <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="10"/>
            <Setter Property="Template">
              <Setter.Value>
                <ControlTemplate TargetType="Button">
                  <Border Name="Bd" Background="Transparent"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                  <ControlTemplate.Triggers>
                    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#26FFFFFF"/></Trigger>
                    <Trigger Property="IsPressed" Value="True"><Setter TargetName="Bd" Property="Background" Value="#14FFFFFF"/></Trigger>
                  </ControlTemplate.Triggers>
                </ControlTemplate>
              </Setter.Value>
            </Setter>
          </Style>
        </StackPanel.Resources>
        <Button Name="CapMin" Content="&#xE921;" ToolTip="Minimize"/>
        <Button Name="CapMax" Content="&#xE922;" ToolTip="Maximize"/>
        <Button Name="CapClose" Content="&#xE8BB;" ToolTip="Close">
          <Button.Template>
            <ControlTemplate TargetType="Button">
              <Border Name="Bd" Background="Transparent"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#E6C42B1C"/><Setter Property="Foreground" Value="White"/></Trigger>
                <Trigger Property="IsPressed" Value="True"><Setter TargetName="Bd" Property="Background" Value="#B3C42B1C"/></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate>
          </Button.Template>
        </Button>
      </StackPanel>
    </Grid>

  <Grid Grid.Row="1" Name="LauncherRoot" Background="#0D1210">
    <Grid.ColumnDefinitions><ColumnDefinition Width="280"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>

    <!-- Sidebar -->
    <Border Grid.Column="0" Background="#111814" BorderBrush="#1C2620" BorderThickness="0,0,1,0">
      <DockPanel Margin="16,18,16,16">
        <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="4,0,0,22">
          <Border Width="38" Height="38" CornerRadius="9">
            <Border.Background>
              <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#6E9F5E" Offset="0"/><GradientStop Color="#3F5E66" Offset="1"/></LinearGradientBrush>
            </Border.Background>
            <TextBlock Text="D" FontWeight="Bold" FontSize="15" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
            <TextBlock Text="Dre&apos;s Launcher" FontSize="18" FontWeight="Light" FontFamily="Segoe UI Variable Display, Segoe UI Light"/>
            <TextBlock Name="SideSub" Text="your builds" Foreground="#93A197" FontSize="11"/>
          </StackPanel>
        </StackPanel>
        <StackPanel DockPanel.Dock="Bottom">
          <Button Name="BtnLauncherUpdate" Style="{StaticResource Primary}" Visibility="Collapsed" HorizontalAlignment="Stretch" Margin="0,0,0,8"/>
          <Button Name="BtnAdd" Content="+  Add build from GitHub" HorizontalAlignment="Stretch" Margin="0,0,0,8"/>
          <Button Name="BtnServer" HorizontalAlignment="Stretch" Margin="0,0,0,8" Visibility="Collapsed">
            <StackPanel Orientation="Horizontal">
              <Ellipse Name="ServerDot" Width="8" Height="8" Fill="#5A665E" Margin="0,1,9,0" VerticalAlignment="Center"/>
              <TextBlock Name="ServerText" Text="Start server" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button Name="BtnInvite" Content="Copy invite code" HorizontalAlignment="Stretch" Margin="0,0,0,8" Visibility="Collapsed"/>
          <Button Name="BtnJoin" Content="Join server" HorizontalAlignment="Stretch" Margin="0,0,0,8" Visibility="Collapsed"/>
          <Button Name="BtnPortWatch" Content="PortWatch (ports, mods, news)" HorizontalAlignment="Stretch" Margin="0,0,0,8" ToolTip="Opens portwatch-vi.xyz in your browser"/>
          <Button Name="BtnLauncherFolder" Content="Open launcher folder" HorizontalAlignment="Stretch" Margin="0,0,0,10" ToolTip="The launcher's own folder: readme, logs, save library"/>
          <TextBlock Name="Status" Foreground="#93A197" FontSize="11" TextWrapping="Wrap"/>
        </StackPanel>
        <Button Name="HomeNav" DockPanel.Dock="Top" Margin="0,0,0,4" Cursor="Hand" HorizontalContentAlignment="Stretch">
          <Button.Template><ControlTemplate TargetType="Button"><ContentPresenter/></ControlTemplate></Button.Template>
          <Border Name="HomeBd" CornerRadius="10" Padding="10,9" Background="Transparent">
            <Grid>
              <Border Name="HomeMark" Width="3" HorizontalAlignment="Left" Margin="-10,4,0,4" CornerRadius="2" Background="#6E9F5E" Visibility="Collapsed"/>
              <StackPanel Orientation="Horizontal">
                <Border Width="40" Height="40" CornerRadius="9">
                  <Border.Background>
                    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#3E6B4F" Offset="0"/><GradientStop Color="#1E3A33" Offset="1"/></LinearGradientBrush>
                  </Border.Background>
                  <TextBlock Text="⌂" FontSize="20" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,-2,0,0"/>
                </Border>
                <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
                  <TextBlock Text="Home" FontSize="15" FontWeight="SemiBold" Foreground="#E3E9E1"/>
                  <TextBlock Name="HomeSub" Text="Videos and news" FontSize="12" Foreground="#93A197" Margin="0,2,0,0"/>
                </StackPanel>
              </StackPanel>
            </Grid>
          </Border>
        </Button>
        <Button Name="ArcadeNav" DockPanel.Dock="Top" Margin="0,0,0,16" Cursor="Hand" HorizontalContentAlignment="Stretch">
          <Button.Template><ControlTemplate TargetType="Button"><ContentPresenter/></ControlTemplate></Button.Template>
          <Border Name="ArcadeBd" CornerRadius="10" Padding="10,9" Background="Transparent">
            <Grid>
              <Border Name="ArcadeMark" Width="3" HorizontalAlignment="Left" Margin="-10,4,0,4" CornerRadius="2" Background="#6E9F5E" Visibility="Collapsed"/>
              <StackPanel Orientation="Horizontal">
                <Border Width="40" Height="40" CornerRadius="9">
                  <Border.Background>
                    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#8A7346" Offset="0"/><GradientStop Color="#3A3424" Offset="1"/></LinearGradientBrush>
                  </Border.Background>
                  <TextBlock Text="&#xE7FC;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="18" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
                  <TextBlock Text="Arcade" FontSize="15" FontWeight="SemiBold" Foreground="#E3E9E1"/>
                  <TextBlock Text="Games and high scores" FontSize="12" Foreground="#93A197" Margin="0,2,0,0"/>
                </StackPanel>
              </StackPanel>
            </Grid>
          </Border>
        </Button>
        <DockPanel DockPanel.Dock="Top" Margin="6,0,0,8">
          <Button Name="BtnCheck" DockPanel.Dock="Right" Content="↻" FontSize="14" Padding="8,1" Margin="0" Background="Transparent" BorderThickness="0" Foreground="#93A197" ToolTip="Check for updates (also runs when the launcher opens)"/>
          <TextBlock Text="BUILDS" Foreground="#64736A" FontSize="11" FontWeight="SemiBold" VerticalAlignment="Center"/>
        </DockPanel>
        <ListBox Name="List" Background="Transparent" BorderThickness="0" ItemContainerStyle="{StaticResource BuildItem}"
                 ScrollViewer.HorizontalScrollBarVisibility="Disabled" Foreground="#E3E9E1">
          <ListBox.ItemTemplate>
            <DataTemplate>
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <Border Width="40" Height="40" CornerRadius="9" Background="{Binding Badge}" VerticalAlignment="Top">
                  <TextBlock Text="{Binding Initial}" FontWeight="Bold" FontSize="17" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <StackPanel Grid.Column="1" Margin="12,0,0,0">
                  <TextBlock Text="{Binding Name}" FontSize="15" FontWeight="SemiBold"/>
                  <StackPanel Orientation="Horizontal" Margin="0,3,0,0">
                    <Ellipse Width="7" Height="7" Fill="{Binding LineColor}" VerticalAlignment="Center" Margin="0,1,6,0"/>
                    <TextBlock Text="{Binding Short}" Foreground="#93A197" FontSize="12"/>
                  </StackPanel>
                  <TextBlock Text="{Binding Extra}" Foreground="#D8B878" FontSize="11" TextWrapping="Wrap" Margin="0,2,0,0"/>
                </StackPanel>
              </Grid>
            </DataTemplate>
          </ListBox.ItemTemplate>
        </ListBox>
      </DockPanel>
    </Border>

    <!-- Home -->
    <Grid Grid.Column="1" Name="HomeView" Margin="22,18,22,18" Visibility="Collapsed">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <!-- Clock card -->
      <Border Grid.Row="0" CornerRadius="16" Name="HomeHero" Background="#1B2620">
        <Border CornerRadius="16" Padding="28,20">
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0.3">
              <GradientStop Color="#D90B110E" Offset="0"/><GradientStop Color="#990B110E" Offset="0.55"/><GradientStop Color="#330B110E" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
          <DockPanel>
            <Border DockPanel.Dock="Right" Name="ResumeCard" Background="#8C0B110E" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="12" Padding="16,12" VerticalAlignment="Center" Width="300">
              <StackPanel>
                <TextBlock Text="JUMP BACK IN" Foreground="#93A197" FontSize="10" FontWeight="SemiBold"/>
                <TextBlock Name="ResumeName" FontSize="17" FontWeight="SemiBold" Margin="0,3,0,0"/>
                <TextBlock Name="ResumeInfo" Foreground="#C3CEC4" FontSize="12" TextWrapping="Wrap" Margin="0,2,0,10"/>
                <Button Name="BtnResume" Style="{StaticResource Primary}" Content="▶  Play" HorizontalAlignment="Left" Padding="22,7" Margin="0"/>
              </StackPanel>
            </Border>
            <StackPanel VerticalAlignment="Center">
              <TextBlock Name="ClockTime" FontSize="72" FontWeight="Light" FontFamily="Segoe UI Variable Display, Segoe UI Light" Margin="0,-10,0,-6"/>
              <TextBlock Name="ClockDate" FontSize="18" FontWeight="Light" FontFamily="Segoe UI Variable Display, Segoe UI Light" Foreground="#D2DCD1"/>
              <TextBlock Name="ClockNote" FontSize="12" Foreground="#93A197" Margin="0,6,0,0"/>
            </StackPanel>
          </DockPanel>
        </Border>
      </Border>
      <!-- Videos -->
      <Grid Grid.Row="1" Margin="0,14,0,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="340"/></Grid.ColumnDefinitions>
        <Grid Grid.Column="0">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="14"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <Border Grid.Row="0" Background="#141C17" CornerRadius="14" Padding="16,14">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10">
              <TextBlock Name="VodLabel" Text="VIDEO OF THE DAY" Foreground="#86B86F" FontSize="11" FontWeight="SemiBold" VerticalAlignment="Center"/>
            </DockPanel>
            <!-- 16:9 player beside its title: the thumbnail until you press play, then the video itself (sized in code) -->
            <Border Name="PlayerArea">
              <DockPanel>
              <Grid Name="PlayerBox" DockPanel.Dock="Left" VerticalAlignment="Top">
                <Border Name="VodPoster" Background="#1D2722" Cursor="Hand" ToolTip="Play here">
                  <Grid>
                    <Image Name="VodImage" Stretch="UniformToFill"/>
                    <Border Background="#33000000"/>
                    <Border Width="56" Height="56" CornerRadius="28" Background="#E66E9F5E" HorizontalAlignment="Center" VerticalAlignment="Center">
                      <Path Data="M0,0 L0,22 L19,11 Z" Fill="White" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="5,0,0,0"/>
                    </Border>
                  </Grid>
                </Border>
                <Border Name="PlayerHost" Visibility="Collapsed" Background="Black"/>
              </Grid>
              <StackPanel Name="VodTitleBox" Margin="16,0,0,0" VerticalAlignment="Top">
                <TextBlock Name="VodTitle" FontSize="16" FontWeight="SemiBold" TextWrapping="Wrap"/>
                <TextBlock Name="VodMeta" Foreground="#93A197" FontSize="12" Margin="0,4,0,0" TextWrapping="Wrap"/>
                <Button Name="BtnVodYouTube" Content="Open on YouTube" HorizontalAlignment="Left" Margin="0,12,0,0" Padding="12,5"/>
              </StackPanel>
              </DockPanel>
            </Border>
          </DockPanel>
        </Border>
        <!-- Friends: who is playing what, from the shared online service (same as the Arcade's board) -->
        <Border Grid.Row="2" Name="FriendsCard" Background="#141C17" CornerRadius="14" Padding="16,14,8,12">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="0,0,8,8">
              <Button Name="BtnFriendsRefresh" DockPanel.Dock="Right" Content="↻" FontSize="14" Padding="8,1" Margin="0" Background="Transparent" BorderThickness="0" Foreground="#93A197" ToolTip="Check now"/>
              <TextBlock Text="FRIENDS" Foreground="#86B86F" FontSize="11" FontWeight="SemiBold" VerticalAlignment="Center"/>
            </DockPanel>
            <StackPanel DockPanel.Dock="Bottom" Margin="0,8,8,0">
              <TextBlock Name="FriendsInfo" Foreground="#64736A" FontSize="11" TextWrapping="Wrap"/>
              <CheckBox Name="FriendsShare" Content="Show friends what I'm playing" Foreground="#93A197" FontSize="11" Margin="0,6,0,0"
                        ToolTip="Sends your Arcade name and the build you're playing to the shared service while a game runs. Nothing else."/>
            </StackPanel>
            <ListBox Name="FriendList" Background="Transparent" BorderThickness="0" Foreground="#E3E9E1" HorizontalContentAlignment="Stretch"
                     ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.ScrollUnit="Pixel">
              <ListBox.ItemContainerStyle>
                <Style TargetType="ListBoxItem">
                  <Setter Property="Template">
                    <Setter.Value>
                      <ControlTemplate TargetType="ListBoxItem">
                        <Border Name="Bd" Padding="8,6" CornerRadius="9" Background="{Binding RowBg}" Margin="0,0,8,3"><ContentPresenter/></Border>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#1A231E"/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Setter.Value>
                  </Setter>
                </Style>
              </ListBox.ItemContainerStyle>
              <ListBox.ItemTemplate>
                <DataTemplate>
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="18"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                    <Ellipse Width="8" Height="8" Fill="{Binding Dot}" VerticalAlignment="Center"/>
                    <StackPanel Grid.Column="1" Margin="2,0,8,0">
                      <TextBlock Text="{Binding Name}" FontSize="13" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
                      <TextBlock Text="{Binding Doing}" Foreground="{Binding DoingColor}" FontSize="11" TextTrimming="CharacterEllipsis"/>
                    </StackPanel>
                    <TextBlock Grid.Column="2" Text="{Binding When}" Foreground="#64736A" FontSize="11" VerticalAlignment="Center"/>
                  </Grid>
                </DataTemplate>
              </ListBox.ItemTemplate>
            </ListBox>
          </DockPanel>
        </Border>
        </Grid>
        <Border Grid.Column="2" Background="#141C17" CornerRadius="14" Padding="12,14,6,12">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="4,0,8,8">
              <Button Name="BtnVidRefresh" DockPanel.Dock="Right" Content="↻" FontSize="14" Padding="8,1" Margin="0" Background="Transparent" BorderThickness="0" Foreground="#93A197" ToolTip="Check YouTube for new uploads now"/>
              <Button Name="BtnRaceRefresh" DockPanel.Dock="Right" Content="↻" FontSize="14" Padding="8,1" Margin="0" Background="Transparent" BorderThickness="0" Foreground="#93A197" ToolTip="Ask PortWatch for the latest scores now" Visibility="Collapsed"/>
              <StackPanel Orientation="Horizontal">
                <Button Name="HomeTabRace" Cursor="Hand" Margin="0,0,14,0" ToolTip="PortWatch's leaderboard">
                  <Button.Template><ControlTemplate TargetType="Button"><ContentPresenter/></ControlTemplate></Button.Template>
                  <StackPanel><TextBlock Name="HomeTabRaceText" Text="LEADERBOARD" FontSize="11" FontWeight="SemiBold" Foreground="#E3E9E1"/>
                    <Border Name="HomeTabRaceLine" Height="2" CornerRadius="1" Background="#6E9F5E" Margin="0,4,0,0"/></StackPanel>
                </Button>
                <Button Name="HomeTabVideos" Cursor="Hand">
                  <Button.Template><ControlTemplate TargetType="Button"><ContentPresenter/></ControlTemplate></Button.Template>
                  <StackPanel><TextBlock Name="HomeTabVideosText" Text="MORE VIDEOS" FontSize="11" FontWeight="SemiBold" Foreground="#64736A"/>
                    <Border Name="HomeTabVideosLine" Height="2" CornerRadius="1" Background="Transparent" Margin="0,4,0,0"/></StackPanel>
                </Button>
              </StackPanel>
            </DockPanel>
            <Grid>
            <!-- PortWatch's leaderboard -->
            <DockPanel Name="RacePane">
              <TextBlock DockPanel.Dock="Top" Text="Builds tested by the PortWatch Lab community, best score first." Foreground="#64736A" FontSize="11" TextWrapping="Wrap" Margin="4,0,8,8"/>
              <StackPanel DockPanel.Dock="Bottom" Margin="4,8,8,0">
                <TextBlock Name="RaceInfo" Foreground="#64736A" FontSize="11" TextWrapping="Wrap"/>
                <Button Name="BtnRaceSite" Content="Open the full race on PortWatch" HorizontalAlignment="Left" Padding="12,5" Margin="0,8,0,0"/>
              </StackPanel>
              <ListBox Name="RaceList" Background="Transparent" BorderThickness="0" Foreground="#E3E9E1" HorizontalContentAlignment="Stretch"
                       ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.ScrollUnit="Pixel">
                <ListBox.ItemContainerStyle>
                  <Style TargetType="ListBoxItem">
                    <Setter Property="Template">
                      <Setter.Value>
                        <ControlTemplate TargetType="ListBoxItem">
                          <Border Name="Bd" Padding="8,7" CornerRadius="10" Background="{Binding RowBg}" Margin="0,0,0,4">
                            <ContentPresenter/>
                          </Border>
                          <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#1A231E"/></Trigger>
                          </ControlTemplate.Triggers>
                        </ControlTemplate>
                      </Setter.Value>
                    </Setter>
                  </Style>
                </ListBox.ItemContainerStyle>
                <ListBox.ItemTemplate>
                  <DataTemplate>
                    <Grid>
                      <Grid.ColumnDefinitions><ColumnDefinition Width="28"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                      <TextBlock Text="{Binding Rank}" Foreground="{Binding RankColor}" FontSize="17" FontWeight="SemiBold" VerticalAlignment="Top" Margin="0,4,0,0" FontFamily="Segoe UI Variable Display, Segoe UI"/>
                      <StackPanel Grid.Column="1" Margin="2,0,8,0">
                        <StackPanel Orientation="Horizontal">
                          <TextBlock Text="{Binding Name}" FontSize="13" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
                          <Border Background="#6E9F5E" CornerRadius="3" Padding="4,0" Margin="7,0,0,0" VerticalAlignment="Center" Visibility="{Binding MineVis}">
                            <TextBlock Text="YOURS" FontSize="9" FontWeight="Bold" Foreground="White"/>
                          </Border>
                        </StackPanel>
                        <Grid Height="5" Margin="0,6,0,4">
                          <Border Background="#1D2722" CornerRadius="2.5"/>
                          <Border Background="{Binding BarColor}" CornerRadius="2.5" RenderTransformOrigin="0,0.5">
                            <Border.RenderTransform><ScaleTransform ScaleX="{Binding BarFrac}"/></Border.RenderTransform>
                          </Border>
                        </Grid>
                        <TextBlock Text="{Binding Meta}" Foreground="#93A197" FontSize="11"/>
                        <ItemsControl ItemsSource="{Binding Chips}" Margin="0,4,0,0">
                          <ItemsControl.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ItemsControl.ItemsPanel>
                          <ItemsControl.ItemTemplate>
                            <DataTemplate>
                              <Border Background="{Binding Bg}" BorderBrush="{Binding Edge}" BorderThickness="1" CornerRadius="4" Padding="5,0" Margin="0,0,4,2">
                                <TextBlock Text="{Binding Text}" FontSize="10" Foreground="{Binding Fg}"/>
                              </Border>
                            </DataTemplate>
                          </ItemsControl.ItemTemplate>
                        </ItemsControl>
                        <TextBlock Margin="0,3,0,0" FontSize="11" Visibility="{Binding LinkVis}">
                          <Hyperlink NavigateUri="{Binding Url}" Foreground="{Binding LinkColor}" TextDecorations="{x:Null}" ToolTip="{Binding Url}"><Run Text="{Binding Link}"/></Hyperlink>
                        </TextBlock>
                      </StackPanel>
                      <TextBlock Grid.Column="2" Text="{Binding Score}" FontSize="15" FontWeight="SemiBold" VerticalAlignment="Top" Margin="0,2,0,0" Foreground="#E3E9E1"/>
                    </Grid>
                  </DataTemplate>
                </ListBox.ItemTemplate>
              </ListBox>
            </DockPanel>
            <DockPanel Name="VideosPane" Visibility="Collapsed">
            <TextBlock Name="VidInfo" DockPanel.Dock="Bottom" Foreground="#64736A" FontSize="11" TextWrapping="Wrap" Margin="4,8,8,0"/>
            <ListBox Name="VidList" Background="Transparent" BorderThickness="0" Foreground="#E3E9E1" HorizontalContentAlignment="Stretch"
                     ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.ScrollUnit="Pixel">
              <ListBox.ItemContainerStyle>
                <Style TargetType="ListBoxItem">
                  <Setter Property="Cursor" Value="Hand"/>
                  <Setter Property="Template">
                    <Setter.Value>
                      <ControlTemplate TargetType="ListBoxItem">
                        <Border Name="Bd" Padding="6" CornerRadius="10" Background="Transparent" Margin="0,0,0,4">
                          <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#1A231E"/></Trigger>
                          <Trigger Property="IsSelected" Value="True"><Setter TargetName="Bd" Property="Background" Value="#2A3C2C"/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Setter.Value>
                  </Setter>
                </Style>
              </ListBox.ItemContainerStyle>
              <ListBox.ItemTemplate>
                <DataTemplate>
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                    <Border Width="120" Height="68" CornerRadius="7" Background="#1D2722" ClipToBounds="True">
                      <Border.Clip><RectangleGeometry Rect="0,0,120,68" RadiusX="7" RadiusY="7"/></Border.Clip>
                      <Image Source="{Binding Thumb}" Stretch="UniformToFill"/>
                    </Border>
                    <StackPanel Grid.Column="1" Margin="10,0,4,0" VerticalAlignment="Center">
                      <TextBlock Text="{Binding Title}" FontSize="12.5" FontWeight="SemiBold" TextWrapping="Wrap" MaxHeight="36" TextTrimming="CharacterEllipsis"/>
                      <StackPanel Orientation="Horizontal" Margin="0,4,0,0">
                        <Border Background="#6E9F5E" CornerRadius="3" Padding="4,0" Margin="0,0,6,0" VerticalAlignment="Center" Visibility="{Binding NewVis}">
                          <TextBlock Text="NEW" FontSize="9" FontWeight="Bold" Foreground="White"/>
                        </Border>
                        <TextBlock Text="{Binding When}" Foreground="#93A197" FontSize="11"/>
                      </StackPanel>
                    </StackPanel>
                  </Grid>
                </DataTemplate>
              </ListBox.ItemTemplate>
            </ListBox>
            </DockPanel>
            </Grid>
          </DockPanel>
        </Border>
      </Grid>
    </Grid>

    <!-- Arcade: three small games (web pages in lib\games, shown in a WebView2) and their high scores -->
    <Grid Grid.Column="1" Name="ArcadeView" Margin="22,18,22,18" Visibility="Collapsed">
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="360"/></Grid.ColumnDefinitions>
      <Border Grid.Column="0" Background="#141C17" CornerRadius="14" Padding="16,14,16,16">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,12">
            <TextBlock DockPanel.Dock="Left" Text="ARCADE" Foreground="#D8B878" FontSize="11" FontWeight="SemiBold" VerticalAlignment="Center" Margin="0,0,16,0"/>
            <StackPanel Orientation="Horizontal">
              <Button Name="GameMines" Content="Minesweeper" Padding="14,5" Margin="0,0,6,0"/>
              <Button Name="GameSnake" Content="Snake" Padding="14,5" Margin="0,0,6,0"/>
              <Button Name="GamePong" Content="Pong" Padding="14,5" Margin="0"/>
            </StackPanel>
          </DockPanel>
          <Border CornerRadius="12" Background="#141C17" ClipToBounds="True">
            <Grid>
              <TextBlock Name="GameNote" Foreground="#64736A" FontSize="12" HorizontalAlignment="Center" VerticalAlignment="Center" Text="Loading..."/>
              <Border Name="GameHost"/>
            </Grid>
          </Border>
        </DockPanel>
      </Border>
      <Border Grid.Column="2" Background="#141C17" CornerRadius="14" Padding="12,14,6,12">
        <DockPanel>
          <DockPanel DockPanel.Dock="Top" Margin="4,0,8,2">
            <StackPanel Name="ScoreScope" DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
              <Button Name="ScoreOnline" Content="Everyone" Padding="9,2" Margin="0,0,4,0" FontSize="11" ToolTip="Everyone using Dre's Launcher: each player's best"/>
              <Button Name="ScoreLocal" Content="This PC" Padding="9,2" FontSize="11" ToolTip="Every round played on this PC"/>
            </StackPanel>
            <TextBlock Text="HIGH SCORES" Foreground="#D8B878" FontSize="11" FontWeight="SemiBold" VerticalAlignment="Center"/>
          </DockPanel>
          <TextBlock Name="ScoreSub" DockPanel.Dock="Top" Foreground="#64736A" FontSize="11" TextWrapping="Wrap" Margin="4,0,8,8"/>
          <StackPanel Name="ScoreVariants" DockPanel.Dock="Top" Orientation="Horizontal" Margin="4,0,8,10">
            <Button Name="ScoreEasy" Content="Easy" Padding="10,3" Margin="0,0,5,0" FontSize="12"/>
            <Button Name="ScoreMedium" Content="Medium" Padding="10,3" Margin="0,0,5,0" FontSize="12"/>
            <Button Name="ScoreHard" Content="Hard" Padding="10,3" Margin="0" FontSize="12"/>
          </StackPanel>
          <StackPanel DockPanel.Dock="Bottom" Margin="4,8,8,0">
            <DockPanel>
              <TextBlock Text="Playing as" Foreground="#93A197" FontSize="12" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <TextBox Name="PlayerName" MaxLength="16" FontSize="13" Padding="6,3" Background="#1D2722" Foreground="#E3E9E1" BorderBrush="#2A3830" CaretBrush="#E3E9E1"
                       ToolTip="The name your scores go on the board under (16 letters at most)"/>
            </DockPanel>
            <TextBlock Name="ScoreNote" Foreground="#64736A" FontSize="11" TextWrapping="Wrap" Margin="0,8,0,0"/>
          </StackPanel>
          <Grid>
            <TextBlock Name="ScoreEmpty" Foreground="#64736A" FontSize="12" TextWrapping="Wrap" TextAlignment="Center" VerticalAlignment="Center" Margin="10,0"/>
            <ListBox Name="ScoreList" Background="Transparent" BorderThickness="0" Foreground="#E3E9E1" HorizontalContentAlignment="Stretch"
                     ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.ScrollUnit="Pixel" Focusable="False">
              <ListBox.ItemContainerStyle>
                <Style TargetType="ListBoxItem">
                  <Setter Property="Focusable" Value="False"/>
                  <Setter Property="Template">
                    <Setter.Value>
                      <ControlTemplate TargetType="ListBoxItem">
                        <Border Padding="8,7" CornerRadius="10" Background="{Binding RowBg}" Margin="0,0,0,3"><ContentPresenter/></Border>
                      </ControlTemplate>
                    </Setter.Value>
                  </Setter>
                </Style>
              </ListBox.ItemContainerStyle>
              <ListBox.ItemTemplate>
                <DataTemplate>
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="28"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                    <TextBlock Text="{Binding Rank}" Foreground="{Binding RankColor}" FontSize="16" FontWeight="SemiBold" VerticalAlignment="Center" FontFamily="Segoe UI Variable Display, Segoe UI"/>
                    <StackPanel Grid.Column="1" Margin="2,0,8,0" VerticalAlignment="Center">
                      <StackPanel Orientation="Horizontal">
                        <TextBlock Text="{Binding Name}" FontSize="13" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
                        <Border Background="#6E9F5E" CornerRadius="3" Padding="4,0" Margin="7,0,0,0" VerticalAlignment="Center" Visibility="{Binding YouVis}">
                          <TextBlock Text="YOU" FontSize="9" FontWeight="Bold" Foreground="White"/>
                        </Border>
                      </StackPanel>
                      <TextBlock Text="{Binding When}" Foreground="#93A197" FontSize="11" Margin="0,1,0,0"/>
                    </StackPanel>
                    <TextBlock Grid.Column="2" Text="{Binding Score}" FontSize="15" FontWeight="SemiBold" VerticalAlignment="Center"/>
                  </Grid>
                </DataTemplate>
              </ListBox.ItemTemplate>
            </ListBox>
          </Grid>
        </DockPanel>
      </Border>
    </Grid>

    <!-- Main (selected build) -->
    <Grid Grid.Column="1" Name="BuildView" Margin="22,18,22,18">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>

      <!-- Hero -->
      <Border Grid.Row="0" CornerRadius="16" Name="Hero" Background="#1B2620">
        <Border CornerRadius="16" Padding="26,22">
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0.4">
              <GradientStop Color="#EB0B110E" Offset="0"/><GradientStop Color="#B30B110E" Offset="0.5"/><GradientStop Color="#4D0B110E" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="300"/></Grid.ColumnDefinitions>
          <StackPanel Grid.Column="0" Margin="0,0,20,0">
            <Border Name="Pill" HorizontalAlignment="Left" CornerRadius="10" Padding="10,3" Background="#33000000">
              <StackPanel Orientation="Horizontal">
                <Ellipse Name="PillDot" Width="7" Height="7" Fill="#93A197" Margin="0,1,7,0" VerticalAlignment="Center"/>
                <TextBlock Name="PillText" FontSize="12" FontWeight="SemiBold"/>
              </StackPanel>
            </Border>
            <TextBlock Name="DName" FontSize="42" FontWeight="Light" FontFamily="Segoe UI Variable Display, Segoe UI Light" Margin="0,6,0,0"/>
            <TextBlock Name="DInfo" Foreground="#C3CEC4" TextWrapping="Wrap" Margin="0,2,0,16" FontSize="12"/>
            <StackPanel Orientation="Horizontal">
              <Border Background="#40000000" CornerRadius="10" Margin="0,0,12,0">
                <StackPanel Orientation="Horizontal">
                  <RadioButton Name="ConS" Style="{StaticResource Seg}" GroupName="Console" Content="Series S" IsChecked="True"/>
                  <RadioButton Name="ConX" Style="{StaticResource Seg}" GroupName="Console" Content="Series X"/>
                </StackPanel>
              </Border>
              <Button Name="BtnPlay" Style="{StaticResource Primary}" Content="▶  Play" FontSize="16" Padding="34,10" Margin="0,0,12,0"/>
              <Button Name="BtnUpdate" Style="{StaticResource Ghost}" Content="Update" Margin="0,0,8,0" Padding="14,10" Visibility="Collapsed" Foreground="#B8D2E2" BorderBrush="#8DB0C9"/>
              <Button Name="BtnNv" Style="{StaticResource Ghost}" Content="NVIDIA fix" Margin="0,0,8,0" Padding="14,10" Visibility="Collapsed" Foreground="#D8B878" BorderBrush="#D8B878"/>
              <Button Name="BtnMore" Style="{StaticResource Ghost}" Content="More  ▾" Margin="0" Padding="14,10"/>
            </StackPanel>
            <Popup Name="MorePop" PlacementTarget="{Binding ElementName=BtnMore}" Placement="Bottom" StaysOpen="False" AllowsTransparency="True" VerticalOffset="6">
              <Border Background="#162019" BorderBrush="#2E3B33" BorderThickness="1" CornerRadius="10" Padding="6" MinWidth="210">
                <StackPanel>
                  <Button Name="BtnFolder" Style="{StaticResource MenuRow}" Content="Open folder"/>
                  <Button Name="BtnLog" Style="{StaticResource MenuRow}" Content="Open log"/>
                  <Button Name="BtnReport" Style="{StaticResource MenuRow}" Content="Make crash report"/>
                  <Border Height="1" Background="#243029" Margin="6,4"/>
                  <Button Name="BtnRemove" Style="{StaticResource MenuRow}" Content="Remove from list (keeps files)"/>
                  <Button Name="BtnUninstall" Style="{StaticResource MenuRow}" Content="Uninstall..." Foreground="#E79AB0"/>
                </StackPanel>
              </Border>
            </Popup>
          </StackPanel>
          <!-- Stats -->
          <Border Grid.Column="1" Background="#8C0B110E" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="12" Padding="18,16">
            <StackPanel>
              <TextBlock Text="PLAY TIME" Foreground="#93A197" FontSize="10" FontWeight="SemiBold" Margin="0,0,0,2"/>
              <TextBlock Name="PlayTotal" FontSize="32" FontWeight="Light" FontFamily="Segoe UI Variable Display, Segoe UI Light" Margin="0,0,0,0"/>
              <TextBlock Name="PlayInfo" Foreground="#C3CEC4" FontSize="12" TextWrapping="Wrap"/>
              <Border Height="1" Background="#30FFFFFF" Margin="0,14,0,12"/>
              <TextBlock Text="CURRENT SAVE" Foreground="#93A197" FontSize="10" FontWeight="SemiBold" Margin="0,0,0,2"/>
              <TextBlock Name="SaveMission" FontSize="16" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,3,0,0"/>
              <Grid Margin="0,8,0,4">
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <ProgressBar Name="SaveBar" Height="6" Minimum="0" Maximum="1" Background="#40FFFFFF" Foreground="#6E9F5E" BorderThickness="0" VerticalAlignment="Center"/>
                <TextBlock Name="SavePct" Grid.Column="1" FontWeight="SemiBold" Margin="10,0,0,0"/>
              </Grid>
              <TextBlock Name="SaveWhen" Foreground="#C3CEC4" FontSize="12" TextWrapping="Wrap"/>
            </StackPanel>
          </Border>
        </Grid>
        </Border>
      </Border>

      <!-- Problem card -->
      <Border Grid.Row="1" Name="ProblemCard" Visibility="Collapsed" Margin="0,12,0,0" CornerRadius="12" Padding="16,12" Background="#2A1A1F" BorderBrush="#C9708A" BorderThickness="1">
        <DockPanel>
          <Button Name="BtnProblemClose" DockPanel.Dock="Right" Content="Got it" VerticalAlignment="Center" Margin="8,0,0,0"/>
          <Button Name="BtnProblemReport" DockPanel.Dock="Right" Content="Make crash report" VerticalAlignment="Center" Margin="12,0,0,0"
                  ToolTip="Zips the logs, PC details and what Windows recorded, with your name and addresses hidden, to send to whoever is helping"/>
          <TextBlock DockPanel.Dock="Left" Text="⚠" FontSize="22" Foreground="#E08AA3" Margin="0,0,12,0" VerticalAlignment="Top"/>
          <StackPanel>
            <TextBlock Name="ProblemTitle" FontWeight="SemiBold" FontSize="14"/>
            <TextBlock Name="ProblemFix" Foreground="#D2DCD1" TextWrapping="Wrap" Margin="0,3,0,0"/>
            <TextBlock Name="ProblemMeta" Foreground="#93A197" FontSize="11" Margin="0,4,0,0"/>
          </StackPanel>
        </DockPanel>
      </Border>

      <!-- Tabs -->
      <Border Grid.Row="2" Margin="0,14,0,0" Background="#141C17" CornerRadius="14" Padding="14,8,14,14">
        <TabControl Name="Tabs">
          <TabItem Header="Release notes">
            <TextBox Name="Notes" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" FontFamily="Consolas" FontSize="12" Padding="10" Margin="0,10,0,0" BorderThickness="0"/>
          </TabItem>
          <TabItem Name="SavesTab" Header="Saves">
            <DockPanel Margin="0,12,0,0">
              <TextBlock Name="SaveCurrent" DockPanel.Dock="Top" TextWrapping="Wrap" Margin="0,0,0,10"/>
              <WrapPanel DockPanel.Dock="Top">
                <Button Name="BtnSaveLoad" Style="{StaticResource Primary}" Content="Load into this build"/>
                <Button Name="BtnSaveCopy" Content="Save a copy of current saves"/>
                <Button Name="BtnSaveImport" Content="Import saves from a folder..." ToolTip="Copy saves from another build's folder (or a backup) into the save library. That folder is only read."/>
                <Button Name="BtnSaveDelete" Content="Delete copy"/>
                <Button Name="BtnSaveFolder" Content="Open save library"/>
                <CheckBox Name="SaveKeepSettings" Content="Keep this build's in-game settings" IsChecked="True" VerticalAlignment="Center" Margin="4,0,0,8"/>
              </WrapPanel>
              <TextBlock DockPanel.Dock="Bottom" Foreground="#93A197" TextWrapping="Wrap" Margin="0,8,0,0" FontSize="12"
                Text="Pick a save set and click Load to make it this build's saves. Before anything is replaced, this build's current saves are copied into the library, so a load can always be undone by loading that copy back."/>
              <ListView Name="SaveList">
                <ListView.View>
                  <GridView>
                    <GridViewColumn Header="Save set" Width="230" DisplayMemberBinding="{Binding Name}"/>
                    <GridViewColumn Header="Mission" Width="170" DisplayMemberBinding="{Binding Mission}"/>
                    <GridViewColumn Header="Story" Width="60" DisplayMemberBinding="{Binding Story}"/>
                    <GridViewColumn Header="Last saved" Width="125" DisplayMemberBinding="{Binding Played}"/>
                    <GridViewColumn Header="Type" Width="120" DisplayMemberBinding="{Binding Type}"/>
                    <GridViewColumn Header="Copied" Width="125" DisplayMemberBinding="{Binding Created}"/>
                  </GridView>
                </ListView.View>
              </ListView>
            </DockPanel>
          </TabItem>
          <TabItem Name="ModsTab" Header="Mods">
            <DockPanel Margin="0,12,0,0">
              <WrapPanel DockPanel.Dock="Top">
                <Button Name="BtnModFind" Style="{StaticResource Primary}" Content="Find mods"/>
                <Button Name="BtnModGit" Content="+ Add from GitHub"/>
                <Button Name="BtnModFile" Content="+ Add file"/>
                <Button Name="BtnModToggle" Content="Turn off"/>
                <Button Name="BtnModUpdate" Content="Update"/>
                <Button Name="BtnModRemove" Content="Remove"/>
                <Button Name="BtnModFolder" Content="Open mods folder"/>
              </WrapPanel>
              <TextBlock Name="ModHint" DockPanel.Dock="Bottom" Foreground="#93A197" TextWrapping="Wrap" Margin="0,8,0,0" FontSize="12"
                Text="Mods are .dll/.asi files in the build's mods folder and load when the game starts. They run their own code on your PC: add only ones you trust. Turning one off moves it to mods-disabled; Remove sends it to the Recycle Bin."/>
              <ListView Name="ModList">
                <ListView.View>
                  <GridView>
                    <GridViewColumn Header="On" Width="44" DisplayMemberBinding="{Binding OnText}"/>
                    <GridViewColumn Header="Mod" Width="190" DisplayMemberBinding="{Binding Name}"/>
                    <GridViewColumn Header="Version" Width="90" DisplayMemberBinding="{Binding Version}"/>
                    <GridViewColumn Header="Source" Width="200" DisplayMemberBinding="{Binding Source}"/>
                    <GridViewColumn Header="Status" Width="150" DisplayMemberBinding="{Binding Status}"/>
                  </GridView>
                </ListView.View>
              </ListView>
            </DockPanel>
          </TabItem>
          <TabItem Name="SettingsTab" Header="Settings">
            <DockPanel Margin="0,12,0,0">
              <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10">
                <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                  <Button Name="BtnSetUndo" Content="Undo changes" Margin="0,0,8,0"/>
                  <Button Name="BtnSetFile" Content="Open settings.ini" Margin="0,0,8,0"/>
                  <Button Name="BtnSetSave" Style="{StaticResource Primary}" Content="Save" Margin="0" Padding="22,8"/>
                </StackPanel>
                <StackPanel Orientation="Horizontal">
                  <Border Background="#1D2722" CornerRadius="10" Margin="0,0,10,0">
                    <StackPanel Orientation="Horizontal">
                      <RadioButton Name="SetMain" Style="{StaticResource Seg}" GroupName="SetGroup" Content="Main" IsChecked="True"/>
                      <RadioButton Name="SetAdv" Style="{StaticResource Seg}" GroupName="SetGroup" Content="Advanced"/>
                    </StackPanel>
                  </Border>
                  <Grid Width="200" Height="32" Margin="0,0,10,0" VerticalAlignment="Center">
                    <TextBox Name="SetSearch" VerticalContentAlignment="Center" Padding="6,0" ToolTip="Search all settings by name or description"/>
                    <TextBlock Name="SetSearchHint" Text="Search settings..." Foreground="#64736A" Margin="10,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
                  </Grid>
                  <CheckBox Name="SetChanged" Content="Only changed from default" VerticalAlignment="Center"/>
                </StackPanel>
              </DockPanel>
              <TextBlock Name="SetInfo" DockPanel.Dock="Bottom" Foreground="#93A197" TextWrapping="Wrap" Margin="0,8,0,0" FontSize="12"/>
              <ListBox Name="SetList" Background="#101612" BorderBrush="#243029" Foreground="#E3E9E1" HorizontalContentAlignment="Stretch"
                       ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.ScrollUnit="Pixel">
                <ListBox.ItemContainerStyle>
                  <Style TargetType="ListBoxItem">
                    <Setter Property="Template">
                      <Setter.Value>
                        <ControlTemplate TargetType="ListBoxItem">
                          <Border Name="Bd" Padding="12,8" BorderBrush="#1A231E" BorderThickness="0,0,0,1" Background="Transparent">
                            <ContentPresenter/>
                          </Border>
                          <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="#141C17"/></Trigger>
                          </ControlTemplate.Triggers>
                        </ControlTemplate>
                      </Setter.Value>
                    </Setter>
                  </Style>
                </ListBox.ItemContainerStyle>
                <ListBox.ItemTemplate>
                  <DataTemplate>
                    <Grid>
                      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="190"/></Grid.ColumnDefinitions>
                      <StackPanel Margin="0,0,14,0">
                        <StackPanel Orientation="Horizontal">
                          <TextBlock Text="{Binding Name}" FontWeight="SemiBold" FontSize="13"/>
                          <TextBlock Text="{Binding Mark}" Foreground="#86B86F" FontSize="11" Margin="8,2,0,0"/>
                        </StackPanel>
                        <TextBlock Text="{Binding Help}" Foreground="#93A197" FontSize="11.5" TextWrapping="Wrap" Margin="0,2,0,0"/>
                      </StackPanel>
                      <TextBlock Grid.Column="1" Text="{Binding When}" Foreground="#D8B878" FontSize="11" VerticalAlignment="Center" Margin="0,0,12,0"/>
                      <ComboBox Grid.Column="2" ItemsSource="{Binding Values}" SelectedItem="{Binding Value, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" VerticalAlignment="Center"/>
                    </Grid>
                  </DataTemplate>
                </ListBox.ItemTemplate>
              </ListBox>
            </DockPanel>
          </TabItem>
        </TabControl>
      </Border>
    </Grid>
  </Grid>

    <!-- The LLM window: see-through over the garden picture. The chat itself (lib\Ai.ps1) sits in ChatHost,
         or in its own floating window when popped out. -->
    <Grid Grid.Row="1" Name="LlmView" Visibility="Collapsed" Background="#990D1210">
      <Grid Name="ChatHost"/>
      <StackPanel Name="PoppedNote" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Center">
        <TextBlock Text="✦" FontSize="40" Foreground="#86B86F" HorizontalAlignment="Center"/>
        <TextBlock Text="The chat is open in its own window" FontSize="20" FontWeight="Light" HorizontalAlignment="Center" Margin="0,8,0,14"/>
        <Button Name="BtnPopIn" Content="Bring it back here" HorizontalAlignment="Center" Padding="16,7" Margin="0"/>
      </StackPanel>
    </Grid>
    <Border Name="FullHost" Grid.RowSpan="2" Background="Black" Visibility="Collapsed" Panel.ZIndex="50"/>
  </Grid>
</Window>
'@

$win = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'ArcadeNav', 'ArcadeBd', 'ArcadeMark', 'ArcadeView', 'GameMines', 'GameSnake', 'GamePong', 'GameNote', 'GameHost', 'BtnRaceRefresh', 'RaceInfo', 'BtnRaceSite', 'RaceList',
             'HomeTabRace', 'HomeTabRaceText', 'HomeTabRaceLine', 'HomeTabVideos', 'HomeTabVideosText', 'HomeTabVideosLine', 'RacePane', 'VideosPane',
             'ScoreSub', 'ScoreVariants', 'ScoreEasy', 'ScoreMedium', 'ScoreHard', 'PlayerName', 'ScoreNote', 'ScoreEmpty', 'ScoreList', 'ScoreScope', 'ScoreOnline', 'ScoreLocal',
             'BtnAdd', 'BtnLauncherUpdate', 'BtnCheck', 'BtnServer', 'BtnInvite', 'BtnJoin','ServerDot', 'ServerText', 'BtnPortWatch','BtnLauncherFolder', 'Status', 'List', 'DName', 'DInfo', 'BtnPlay', 'BtnMore', 'MorePop', 'BtnUpdate', 'BtnNv', 'BtnFolder', 'BtnLog', 'BtnRemove', 'Notes',
             'SideSub', 'ConS', 'ConX', 'Pill', 'PillDot', 'PillText', 'PlayTotal', 'PlayInfo', 'SaveMission', 'SaveBar', 'SavePct', 'SaveWhen',
             'ProblemCard', 'BtnProblemClose', 'BtnProblemReport', 'BtnReport', 'ProblemTitle', 'ProblemFix', 'ProblemMeta', 'BtnUninstall', 'BtnModFind',
             'SettingsTab', 'SetMain', 'SetAdv', 'SetSearch', 'SetChanged', 'SetInfo', 'SetList', 'BtnSetUndo', 'BtnSetFile', 'BtnSetSave',
             'VidInfo', 'VidList', 'BtnVidRefresh', 'HomeNav', 'HomeBd', 'HomeMark', 'HomeSub', 'HomeView', 'BuildView', 'HomeHero', 'ClockTime', 'ClockDate', 'ClockNote', 'ResumeCard', 'ResumeName', 'ResumeInfo', 'BtnResume', 'FriendsCard', 'BtnFriendsRefresh', 'FriendsInfo', 'FriendsShare', 'FriendList', 'BtnVodYouTube', 'VodLabel', 'VodTitle', 'VodMeta', 'VodPoster', 'VodImage', 'PlayerBox', 'PlayerHost', 'PlayerArea', 'FullHost', 'VodTitleBox', 'AppRoot', 'TabBarBg', 'CapMin', 'CapMax', 'CapClose', 'CaptionButtons', 'TabBar', 'TabStrip', 'BtnPopOut', 'LauncherRoot', 'LlmView', 'ChatHost', 'PoppedNote', 'BtnPopIn', 'TabQDot',
             'TabL', 'TabLFL', 'TabLBody', 'TabLLine', 'TabLIcon', 'TabLText', 'TabLFR', 'TabQ', 'TabQFL', 'TabQBody', 'TabQLine', 'TabQIcon', 'TabQText', 'TabQFR',
             'SavesTab', 'SaveCurrent', 'BtnSaveLoad', 'BtnSaveCopy', 'BtnSaveImport', 'BtnSaveDelete', 'BtnSaveFolder', 'SaveKeepSettings', 'SaveList',
             'Tabs', 'ModsTab', 'BtnModGit', 'BtnModFile', 'BtnModToggle', 'BtnModUpdate', 'BtnModRemove', 'BtnModFolder', 'ModList') { $ui[$n] = $win.FindName($n) }
$modScript = Join-Path $PSScriptRoot 'lib\Install-Mod.ps1'

# Small things the launcher remembers: the console picked per build, crash notices already seen.
# Top card background: assets\garden.jpg (from your desktop). Replace that file to change it.
$heroImage = Join-Path $PSScriptRoot 'assets\garden.jpg'
if (Test-Path $heroImage) {
    try {
        $bmp = New-Object Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit(); $bmp.UriSource = [Uri]$heroImage; $bmp.CacheOption = 'OnLoad'; $bmp.EndInit()
        $brush = New-Object Windows.Media.ImageBrush $bmp
        $brush.Stretch = 'UniformToFill'; $brush.AlignmentY = 'Center'; $brush.AlignmentX = 'Right'
        $win.FindName('Hero').Background = $brush
        $win.FindName('HomeHero').Background = $brush.Clone()
        $g = $brush.Clone(); $g.AlignmentX = 'Center'; $win.FindName('AppRoot').Background = $g
    } catch { }
}

$stateFile = Join-Path $PSScriptRoot 'launcher-state.json'
function Read-LState {
    $h = @{ console = @{}; dismissed = @{} }
    if (Test-Path $stateFile) {
        try {
            $j = [IO.File]::ReadAllText($stateFile) | ConvertFrom-Json
            foreach ($k in 'console', 'dismissed') { if ($j.$k) { foreach ($p in $j.$k.PSObject.Properties) { $h[$k][$p.Name] = $p.Value } } }
            if ($j.videosSeen) { $h.videosSeen = "$($j.videosSeen)" }   # newest upload already shown in the Videos tab
            if ($j.arcadeGame) { $h.arcadeGame = "$($j.arcadeGame)" }   # the Arcade's last game
            if ($j.homeTab) { $h.homeTab = "$($j.homeTab)" }            # Home's right card: race or videos
            if ($j.playerName) { $h.playerName = "$($j.playerName)" }   # the name on the Arcade's high scores
            if ($j.scoreScope) { $h.scoreScope = "$($j.scoreScope)" }   # the Arcade board shown: online (everyone) or local (this PC)
            if ($j.joinCode) { $h.joinCode = "$($j.joinCode)" }         # the FasterMP invite code Join server uses (this PC only)
            if ($j.shareActivity) { $h.shareActivity = "$($j.shareActivity)" }   # Friends card: on (default) or off
        } catch { }
    }
    $h
}
function Save-LState { [IO.File]::WriteAllText($stateFile, ($script:lstate | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false)) }
$script:lstate = Read-LState
$probCache = @{}      # name -> @{ key = last session end; problem }
$script:settingConsole = $false

$state = @{}          # name -> results of the last check
$procs = @{}          # name -> update/NVIDIA process started from here
$script:check = $null # background GitHub check

function Get-ExeProcess($b) {
    $exe = Get-Prop $b 'exe' ''
    if (-not $exe) { return $null }
    Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exe)) -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($b.folder.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
}

$palette = '#5F8F53', '#5C6F80', '#B9687F', '#8A6A4F', '#3E6B4F', '#6F7F78', '#A8574F', '#3F7672'   # moss, roof tile, azalea, wet wood, pine, stone, maple, pond
function Get-Badge([string]$name) {
    $h = 0; foreach ($ch in $name.ToCharArray()) { $h = ($h * 31 + [int]$ch) % 1000003 }
    $palette[$h % $palette.Count]
}

# The last session's problem, if it ended with a known error (cached per session).
function Get-BuildProblem($b) {
    $last = @(Get-Sessions $b) | Select-Object -Last 1
    if (-not $last) { return $null }
    $key = $last.End.ToString('o')
    if (-not $probCache[$b.name] -or $probCache[$b.name].key -ne $key) { $probCache[$b.name] = @{ key = $key; problem = (Get-RunProblem $b $last) } }
    $pr = $probCache[$b.name].problem
    if ($pr -and $script:lstate.dismissed[$b.name] -eq $key) { return $null }
    $pr
}

function Get-Row($b) {
    $s = $state[$b.name]
    $busy = $procs[$b.name] -and -not $procs[$b.name].HasExited
    $installed = if ($s) { $s.installed } else { $null }
    $ro = [bool](Get-Prop $b 'readOnly' $false)
    $short = ''; $color = '#64736A'; $pill = ''
    if (Get-ExeProcess $b) { $short = 'Running'; $color = '#86B86F'; $pill = 'Running' }
    elseif ($busy) { $short = 'Working... (see its window)'; $color = '#D8B878'; $pill = 'Working' }
    elseif (-not $s) { $short = 'Checking...'; $pill = 'Checking...' }
    elseif (-not $installed) { $short = 'Not installed'; $color = '#D8B878'; $pill = 'Not installed' }
    elseif ($s.error) { $short = "$installed · couldn't check"; $pill = "$installed · couldn't check GitHub" }
    elseif ($s.latest -and -not (Test-SameVersion $installed $s.latest) -and -not $ro) { $short = "$installed · update $($s.latest)"; $color = '#8DB0C9'; $pill = "Update available: $($s.latest)" }
    elseif ($s.latest) { $short = "$installed · up to date"; $color = '#86B86F'; $pill = "$installed · up to date" }
    else { $short = "$installed"; $pill = "$installed · no GitHub updates" }
    $extra = @()
    $modUpd = @(if ($s -and $s.mods) { Get-ModRecords $b | Where-Object { $s.mods[$_.name] -and -not (Test-SameVersion $_.tag $s.mods[$_.name]) } })
    if ($modUpd.Count) { $extra += "$($modUpd.Count) mod update(s)" }
    if ($s -and $s.nv -eq 2) { $extra += 'NVIDIA fix needed' }
    if (Get-BuildProblem $b) { $extra += 'Last run ended with an error' }
    [pscustomobject]@{ Name = $b.name; Short = $short; LineColor = $color; Extra = ($extra -join ' · '); Pill = $pill
        Badge = (Get-Badge $b.name); Initial = $b.name.Substring(0, 1).ToUpper(); Build = $b }
}

function Update-List {
    $sel = if ($ui.List.SelectedItem) { $ui.List.SelectedItem.Name } else { $null }
    $script:cfg = Read-Config
    $ui.SideSub.Text = "$(@($script:cfg.builds).Count) build(s) · v$(Get-LauncherVersion)"
    $rows = @($script:cfg.builds | ForEach-Object { Get-Row $_ })
    $ui.List.ItemsSource = $rows
    $pick = $rows | Where-Object Name -eq $sel | Select-Object -First 1
    if (-not $pick -and $rows -and $script:view -notin 'home', 'arcade') { $pick = $rows[0] }
    $ui.List.SelectedItem = $pick
    Update-Details
}

function Update-Details {
    $row = $ui.List.SelectedItem
    foreach ($b in 'BtnPlay', 'BtnUpdate', 'BtnNv', 'BtnFolder', 'BtnLog', 'BtnRemove', 'BtnUninstall', 'BtnMore') { $ui[$b].IsEnabled = $false }
    $ui.BtnUpdate.Visibility = 'Collapsed'; $ui.BtnNv.Visibility = 'Collapsed'
    $ui.ProblemCard.Visibility = 'Collapsed'
    if (-not $row) {
        $ui.ModsTab.IsEnabled = $false; $ui.SavesTab.IsEnabled = $false; $ui.SettingsTab.IsEnabled = $false; $ui.ModList.ItemsSource = $null
        $ui.DName.Text = 'No builds yet'; $ui.DInfo.Text = 'Click "+ Add build from GitHub" to add one.'; $ui.Notes.Text = ''; $ui.PillText.Text = ''
        return
    }
    $b = $row.Build; $s = $state[$b.name]
    $ro = [bool](Get-Prop $b 'readOnly' $false)
    $repo = Get-Prop $b 'repo' ''
    $running = [bool](Get-ExeProcess $b)
    $busy = $procs[$b.name] -and -not $procs[$b.name].HasExited
    $installed = if ($s) { $s.installed } else { $null }

    $ui.DName.Text = $b.name
    $ui.PillText.Text = $row.Pill
    $ui.PillDot.Fill = $row.LineColor
    $info = @($b.folder)
    if ($repo) { $info += "github.com/$repo" }
    if ($s -and $s.latest) { $info += "latest release $($s.latest) ($($s.published))" }
    $ui.DInfo.Text = $info -join '   ·   '
    $ui.Notes.Text = if ($s -and $s.notes) { $s.notes } elseif (-not $repo) { '(this build has no GitHub repository, so there are no release notes or updates)' } else { '' }

    # Console switch: remembered per build.
    $script:settingConsole = $true
    $hasX = [bool](Get-Prop $b 'playSeriesX' '')
    $ui.ConX.IsEnabled = $hasX
    if ($hasX -and $script:lstate.console[$b.name] -eq 'X') { $ui.ConX.IsChecked = $true } else { $ui.ConS.IsChecked = $true }
    $script:settingConsole = $false

    $hasExe = [bool]$installed
    $canPlay = $hasExe -and -not $running -and -not $busy -and (Get-Prop $b 'play' '')
    $ui.BtnPlay.IsEnabled = $canPlay
    $ui.BtnPlay.Content = if ($running) { 'Running' } else { '▶  Play' }
    $ui.BtnMore.IsEnabled = $true
    $ui.BtnFolder.IsEnabled = Test-Path $b.folder
    $ui.BtnLog.IsEnabled = Test-Path (Join-Path $b.folder (Get-Prop $b 'log' 'logs\play.log'))
    $ui.BtnRemove.IsEnabled = -not $running -and -not $busy
    $ui.BtnUninstall.IsEnabled = -not $running -and -not $busy -and -not $ro -and (Test-Path $b.folder)
    if (-not $ro -and $repo -and -not $running -and -not $busy) {
        if (-not $installed) { $ui.BtnUpdate.Content = 'Install'; $ui.BtnUpdate.IsEnabled = $true }
        elseif ($s.latest -and -not (Test-SameVersion $installed $s.latest)) { $ui.BtnUpdate.Content = "Update to $($s.latest)"; $ui.BtnUpdate.IsEnabled = $true }
    }
    if ($ui.BtnUpdate.IsEnabled) { $ui.BtnUpdate.Visibility = 'Visible' }
    $ui.BtnNv.IsEnabled = -not $ro -and $hasExe -and $s -and $s.nv -eq 2 -and -not $busy
    if ($ui.BtnNv.IsEnabled) { $ui.BtnNv.Visibility = 'Visible' }

    # Play time (from the play scripts' sessions.csv).
    $sessions = @(Get-Sessions $b)
    if ($sessions) {
        $total = ($sessions | Measure-Object Seconds -Sum).Sum
        $ui.PlayTotal.Text = Format-Duration $total
        $last = $sessions[-1]
        $ui.PlayInfo.Text = "$($sessions.Count) session(s) · last played $(Format-When $last.End) for $(Format-Duration $last.Seconds)"
    } else {
        $ui.PlayTotal.Text = '—'
        $ui.PlayInfo.Text = 'Not played yet.'
    }
    # Current save (read from the save headers).
    $sum = Get-SaveSummary (Join-Path $b.folder 'data')
    if ($sum.Mission) {
        $ui.SaveMission.Text = $sum.Mission
        $ui.SaveBar.Value = [double]$sum.Progress
        $ui.SavePct.Text = Format-Progress $sum.Progress
        $ui.SaveWhen.Text = "Saved $(Format-When $sum.LastPlayed) · $($sum.Slots) slot(s)"
    } else {
        $ui.SaveMission.Text = 'No saves yet'; $ui.SaveBar.Value = 0; $ui.SavePct.Text = ''; $ui.SaveWhen.Text = 'Load one from the Saves tab.'
    }
    # Crash explainer.
    $pr = Get-BuildProblem $b
    if ($pr -and -not $running) {
        $ui.ProblemTitle.Text = "Last run: $($pr.Title)"
        $ui.ProblemFix.Text = $pr.Fix
        $ui.ProblemMeta.Text = "Ended $(Format-When $pr.When) with exit code $($pr.Code). Open log for the details."
        $ui.ProblemCard.Visibility = 'Visible'
    }

    $ui.ModsTab.IsEnabled = -not $ro -and $hasExe
    $ui.SavesTab.IsEnabled = -not $ro -and $hasExe
    $ui.SettingsTab.IsEnabled = -not $ro -and $hasExe
    if (-not $ui.Tabs.SelectedItem.IsEnabled) { $ui.Tabs.SelectedIndex = 0 }
    Update-ModList
    Update-SaveList
    Update-SettingsTab $b $running
}

# ---- Settings tab: the in-game F10 settings (data\<title>\settings.ini), edited before the game starts ----
$script:set = @{ build = $null; path = $null; stamp = $null; table = $null }

function Get-SetChanges {
    $h = @{}
    if ($script:set.table) { foreach ($r in $script:set.table.Rows) { if ($r.Value -ne $r.Saved) { $h[$r.Key] = $r.Value } } }
    $h
}

function Import-SettingsTable([string]$path) {
    $dt = New-Object Data.DataTable
    foreach ($c in 'Grp', 'Key', 'Name', 'Help', 'Value', 'Saved', 'When') { [void]$dt.Columns.Add($c, [string]) }
    [void]$dt.Columns.Add('Values', [object])
    foreach ($s in Read-GameSettings $path) {
        $r = $dt.NewRow()
        $r.Grp = if ($s.Section -eq 'untested') { 'Advanced' } else { 'Main' }
        $r.Key = $s.Key; $r.Name = $s.Name; $r.Value = $s.Value; $r.Saved = $s.Value
        $r.Help = $s.Help + $(if ($s.Section -eq 'untested') { '  (VODKA: effect on PC not verified)' })
        $r.When = if ($s.Restart) { 'restart needed' } else { '' }
        $r.Values = [string[]]$s.Values
        $dt.Rows.Add($r)
    }
    [void]$dt.Columns.Add('Mark', [string], "IIF(Value <> Saved, 'not saved yet', '')")
    $dt.AcceptChanges()
    , $dt    # the comma stops PowerShell unrolling the table into rows
}

function Set-SettingsFilter {
    $t = $script:set.table; if (-not $t) { return }
    $parts = @()
    $q = $ui.SetSearch.Text.Trim()
    if ($q) {
        $e = ($q -replace "'", "''") -replace '([\[\]\*%])', '[$1]'
        $parts += "(Name LIKE '*$e*' OR Help LIKE '*$e*' OR Key LIKE '*$e*')"     # a search looks in both groups
    } else { $parts += "Grp = '$(if ($ui.SetAdv.IsChecked) { 'Advanced' } else { 'Main' })'" }
    if ($ui.SetChanged.IsChecked) { $parts += "Value <> 'default'" }
    $t.DefaultView.RowFilter = $parts -join ' AND '
    Update-SettingsInfo
}

function Update-SettingsInfo {
    $b = $script:set.build; if (-not $b) { return }
    $n = (Get-SetChanges).Count
    $running = [bool](Get-ExeProcess $b)
    $ui.BtnSetSave.IsEnabled = $n -gt 0 -and -not $running
    $ui.BtnSetUndo.IsEnabled = $n -gt 0
    $ui.BtnSetSave.Content = if ($n) { "Save ($n)" } else { 'Save' }
    $shown = @($script:set.table.DefaultView).Count
    $ui.SetInfo.Text = if ($running) { "$($b.name) is running: change settings in game with F10 (it saves them itself). Saving here is off until the game closes." }
        else { "$shown setting(s) shown. These are the in-game F10 settings of $($b.name), saved in its settings.ini. 'default' leaves the game's own value; 'restart needed' ones apply at the next start, the rest also change live in F10. Each save keeps the previous file as settings.ini.launcher-backup." }
}

function Update-SettingsTab($b, [bool]$running) {
    $path = Get-GameSettingsPath $b
    $old = $script:set
    if ($old.build -and $old.build.name -ne $b.name) {
        $pending = Get-SetChanges
        if ($pending.Count -and $old.path -and -not (Test-BuildRunning $old.build)) {
            if ([Windows.MessageBox]::Show($win, "Save your $($pending.Count) unsaved setting change(s) for $($old.build.name)?", 'Settings', 'YesNo', 'Question') -eq 'Yes') {
                try { Save-GameSettings $old.path $pending } catch { [Windows.MessageBox]::Show($win, $_.Exception.Message, 'Settings', 'OK', 'Error') | Out-Null }
            }
        }
    }
    $stamp = if ($path) { (Get-Item -LiteralPath $path).LastWriteTimeUtc } else { $null }
    $reload = (-not $old.build) -or $old.build.name -ne $b.name -or $old.path -ne $path -or ($stamp -ne $old.stamp -and (Get-SetChanges).Count -eq 0)
    $script:set.build = $b
    if ($reload) {
        $script:set.path = $path; $script:set.stamp = $stamp; $script:set.table = $null
        if ($path) {
            try { $script:set.table = Import-SettingsTable $path } catch { $ui.SetInfo.Text = "Couldn't read $path : $($_.Exception.Message)" }
        }
        $ui.SetList.ItemsSource = if ($script:set.table) { $script:set.table.DefaultView } else { $null }
        Set-SettingsFilter
    }
    $ui.BtnSetFile.IsEnabled = [bool]$path
    if (-not $path) {
        $ui.BtnSetSave.IsEnabled = $false; $ui.BtnSetUndo.IsEnabled = $false
        $ui.SetInfo.Text = "$($b.name) has no settings file yet. Start it once and the game creates one (or press F10 in game)."
        return
    }
    $ui.SetList.IsEnabled = -not $running
    Update-SettingsInfo
}

function Format-When($d) { if ($d) { ([datetime]$d).ToString('yyyy-MM-dd HH:mm') } else { '' } }

function Update-SaveList {
    $row = $ui.List.SelectedItem
    $sel = if ($ui.SaveList.SelectedItem) { $ui.SaveList.SelectedItem.Key } else { $null }
    $rows = @()
    if ($row -and $ui.SavesTab.IsEnabled) {
        $b = (Read-Config).builds | Where-Object name -eq $row.Name | Select-Object -First 1
        $cur = Get-SaveSummary (Join-Path $b.folder 'data')
        $ui.SaveCurrent.Text = if ($cur.Files) { "$($b.name)'s saves now: $(if ($cur.Mission) { "'$($cur.Mission)', $(Format-Progress $cur.Progress) of the story, " })last saved $(Format-When $cur.LastPlayed), $($cur.Slots) save slot(s)." } else { "$($b.name) has no saves yet." }
        foreach ($src in @(Get-SaveSources $b)) {
            $rows += [pscustomobject]@{ Key = "$($src.Kind)|$($src.Root)"; Name = $src.Name
                Type = $(if ($src.Kind -eq 'build') { 'Another build' } else { "Copy (of $($src.From))" })
                Played = (Format-When $src.Summary.LastPlayed); Slots = $src.Summary.Slots; Mission = $src.Summary.Mission; Story = (Format-Progress $src.Summary.Progress); Created = (Format-When $src.Created); Source = $src; Build = $b }
        }
    } else { $ui.SaveCurrent.Text = '' }
    $ui.SaveList.ItemsSource = $rows
    $ui.SaveList.SelectedItem = $rows | Where-Object Key -eq $sel | Select-Object -First 1
    Update-SaveButtons
}

function Update-SaveButtons {
    $row = $ui.List.SelectedItem
    $busy = $row -and $procs[$row.Name] -and -not $procs[$row.Name].HasExited
    $running = $row -and [bool](Get-ExeProcess $row.Build)
    $free = $row -and $ui.SavesTab.IsEnabled -and -not $busy -and -not $running
    $s = $ui.SaveList.SelectedItem
    $ui.BtnSaveLoad.IsEnabled = $free -and $s
    $ui.BtnSaveCopy.IsEnabled = [bool]($row -and $ui.SavesTab.IsEnabled)
    $ui.BtnSaveDelete.IsEnabled = [bool]($s -and $s.Source.Kind -eq 'copy')
    $ui.BtnSaveFolder.IsEnabled = $true
}

function Update-ModList {
    $row = $ui.List.SelectedItem
    $sel = if ($ui.ModList.SelectedItem) { $ui.ModList.SelectedItem.Name } else { $null }
    $rows = @()
    if ($row -and $ui.ModsTab.IsEnabled) {
        $b = (Read-Config).builds | Where-Object name -eq $row.Name | Select-Object -First 1
        $latest = if ($state[$row.Name] -and $state[$row.Name].mods) { $state[$row.Name].mods } else { @{} }
        foreach ($m in @(Get-ModList $b)) {
            $st = if (-not $m.Present) { 'files missing' }
                  elseif ($m.Repo -and $latest[$m.Name] -and -not (Test-SameVersion $m.Version $latest[$m.Name])) { "update: $($latest[$m.Name])" }
                  elseif ($m.Repo -and $latest[$m.Name]) { 'up to date' } else { '' }
            $rows += [pscustomobject]@{ OnText = $(if ($m.Enabled) { 'on' } else { 'off' }); Name = $m.Name; Version = $m.Version; Source = $m.Source
                Status = $st; Latest = $latest[$m.Name]; Mod = $m; Build = $b }
        }
    }
    $ui.ModList.ItemsSource = $rows
    $ui.ModList.SelectedItem = $rows | Where-Object Name -eq $sel | Select-Object -First 1
    Update-ModButtons
}

function Update-ModButtons {
    $row = $ui.List.SelectedItem
    $busy = $row -and $procs[$row.Name] -and -not $procs[$row.Name].HasExited
    $running = $row -and [bool](Get-ExeProcess $row.Build)
    $free = $row -and $ui.ModsTab.IsEnabled -and -not $busy -and -not $running
    $m = $ui.ModList.SelectedItem
    $ui.BtnModGit.IsEnabled = $free; $ui.BtnModFile.IsEnabled = $free; $ui.BtnModFind.IsEnabled = $free
    $ui.BtnModFolder.IsEnabled = [bool]($row -and $ui.ModsTab.IsEnabled)
    $ui.BtnModToggle.IsEnabled = $free -and $m -and $m.Mod.Present
    $ui.BtnModToggle.Content = if ($m -and -not $m.Mod.Enabled) { 'Turn on' } else { 'Turn off' }
    $ui.BtnModRemove.IsEnabled = $free -and $m
    $ui.BtnModUpdate.IsEnabled = $free -and $m -and $m.Mod.Repo -and $m.Status -like 'update:*'
}

# GitHub and version checks run in the background so the window stays responsive.
function Start-Check {
    if ($script:check) { return }
    $ui.Status.Text = 'Checking GitHub for new releases...'
    $ui.BtnCheck.IsEnabled = $false
    $builds = @($script:cfg.builds | ForEach-Object { $_ | ConvertTo-Json -Depth 4 })
    $ps = [powershell]::Create()
    [void]$ps.AddScript({
        param($common, $builds)
        . $common
        $out = @{}
        foreach ($j in $builds) {
            $b = $j | ConvertFrom-Json
            $r = @{ installed = $null; latest = $null; notes = ''; published = ''; error = $null; nv = $null; mods = @{} }
            try { $r.installed = Get-InstalledVersion $b } catch { }
            $repo = Get-Prop $b 'repo' ''
            if ($repo) {
                try {
                    $rel = Get-GitHubRelease $repo
                    $r.latest = $rel.tag_name
                    $r.published = ([datetime]$rel.published_at).ToString('yyyy-MM-dd')
                    $r.notes = "$($rel.name)`r`n$($rel.html_url)`r`n`r`n" + (($rel.body -replace "`r", '') -replace "`n", "`r`n")
                } catch { $r.error = ($_.Exception.Message -split "`n")[0] }
            }
            $r.mods = @{}
            foreach ($m in @((Get-Prop $b 'mods' @()) | Where-Object { $_ -and (Get-Prop $_ 'repo' '') })) {
                try { $r.mods[$m.name] = (Get-GitHubRelease $m.repo).tag_name } catch { }
            }
            $exe = Join-Path $b.folder (Get-Prop $b 'exe' 'none.exe')
            if (-not (Get-Prop $b 'readOnly' $false) -and $r.installed -and (Test-Path $exe)) {
                $help = cmd /c "`"$exe`" --help 2>&1" | Out-String
                if ($help -match 'nvprofile') {
                    $env:LARP_CACHE_DIR = Join-Path $b.folder 'cache'; $env:LARP_DATA_DIR = Join-Path $b.folder 'data'
                    cmd /c "`"$exe`" nvprofile >nul 2>&1"
                    $r.nv = $LASTEXITCODE
                }
            }
            $out[$b.name] = $r
        }
        $out
    }).AddArgument((Join-Path $PSScriptRoot 'lib\Common.ps1')).AddArgument($builds)
    $script:check = @{ ps = $ps; handle = $ps.BeginInvoke() }
}

function Complete-Check {
    if (-not $script:check -or -not $script:check.handle.IsCompleted) { return }
    try {
        $res = $script:check.ps.EndInvoke($script:check.handle)
        $h = $res | Select-Object -Last 1
        foreach ($k in $h.Keys) { $state[$k] = $h[$k] }
        $ro = @($script:cfg.builds | Where-Object { Get-Prop $_ 'readOnly' $false } | ForEach-Object name)
        $n = @($state.Keys | Where-Object { $_ -notin $ro -and $state[$_].installed -and $state[$_].latest -and -not (Test-SameVersion $state[$_].installed $state[$_].latest) }).Count
        $ui.Status.Text = "Checked $(Get-Date -Format 'HH:mm'). " + $(if ($n) { "$n update(s) available." } else { 'Everything is up to date.' })
    } catch { $ui.Status.Text = "Check failed: $($_.Exception.Message)" }
    $script:check.ps.Dispose(); $script:check = $null
    $ui.BtnCheck.IsEnabled = $true
    Update-List
}

# ---- Videos tab: the channels' latest uploads (fetched in the background, at most every 6 hours) ----
$script:videoJob = $null; $script:videos = $null; $script:vidNext = [datetime]::MinValue; $script:view = 'home'; $script:vodId = $null; $script:posterId = $null
$script:vidBadgeSeen = $script:lstate.videosSeen      # what counts as NEW while the tab is open

function Start-VideoCheck([switch]$Force) {
    if ($script:videoJob) { return }
    $ch = @(Get-Prop $script:cfg 'channels' @())
    if (-not $ch) { return }
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($common, $chJson, $force)
        . $common
        Update-VideoCache ($chJson | ConvertFrom-Json) -Force:$force | ConvertTo-Json -Depth 4
    }).AddArgument((Join-Path $PSScriptRoot 'lib\Common.ps1')).AddArgument(($ch | ConvertTo-Json -Depth 3 -Compress)).AddArgument([bool]$Force)
    $script:videoJob = @{ ps = $ps; handle = $ps.BeginInvoke() }
    $script:vidNext = (Get-Date).AddHours(1)          # look again in an hour; the cache decides whether to ask YouTube
    $ui.VidInfo.Text = 'Checking for new uploads...'
}

function Complete-VideoCheck {
    if (-not $script:videoJob -or -not $script:videoJob.handle.IsCompleted) { return }
    try {
        $json = $script:videoJob.ps.EndInvoke($script:videoJob.handle) | Select-Object -Last 1
        if ($json) { $script:videos = "$json" | ConvertFrom-Json }
    } catch { }
    $script:videoJob.ps.Dispose(); $script:videoJob = $null
    Update-VideoTab
}

function Format-VideoWhen($published) {
    $t = ([datetime]$published).ToLocalTime(); $today = (Get-Date).Date
    if ($t.Date -eq $today) { "Today $($t.ToString('t'))" } elseif ($t.Date -eq $today.AddDays(-1)) { "Yesterday $($t.ToString('t'))" } else { $t.ToString('ddd d MMM') }
}

function Update-VideoTab {
    if (-not $script:videos) { $script:videos = Read-VideoCache }
    $c = $script:videos
    $ch = @(Get-Prop $script:cfg 'channels' @())
    if (-not $c -or -not $c.videos) {
        $ui.VidList.ItemsSource = $null
        $ui.VidInfo.Text = if ($ch) { "No videos loaded yet. $(if ($c -and $c.error) { "($($c.error))" })" } else { 'No channels set up (builds.json, "channels").' }
        $ui.VodTitle.Text = 'No video yet'; $ui.VodMeta.Text = ''; $ui.HomeSub.Text = 'Videos and news'; return
    }
    $seen = $script:lstate.videosSeen
    if (-not $seen) {                                    # first run: nothing is "new" yet
        $seen = $c.videos[0].Published; $script:lstate.videosSeen = $seen; $script:vidBadgeSeen = $seen; try { Save-LState } catch { }
    }
    $rows = foreach ($v in $c.videos) {
        [pscustomobject]@{ Title = $v.Title; When = (Format-VideoWhen $v.Published); Video = $v
            Thumb = "https://i.ytimg.com/vi/$($v.Id)/mqdefault.jpg"
            NewVis = $(if ($script:vidBadgeSeen -and [string]$v.Published -gt [string]$script:vidBadgeSeen) { 'Visible' } else { 'Collapsed' }) }
    }
    # Video of the day = the newest upload, unless you picked another one from the list.
    $cur = if ($script:vodId) { @($c.videos | Where-Object Id -eq $script:vodId)[0] }
    if (-not $cur) { $cur = $c.videos[0]; $script:vodId = $cur.Id }
    $ui.VidList.ItemsSource = @($rows | Where-Object { $_.Video.Id -ne $cur.Id })
    Show-FeaturedVideo $cur
    $newCount = @($c.videos | Where-Object { [string]$_.Published -gt [string]$seen }).Count
    $ui.HomeSub.Text = if ($newCount) { "$newCount new video$(if ($newCount -gt 1) { 's' })" } else { 'Videos and news' }
    $ui.HomeSub.Foreground = if ($newCount) { '#86B86F' } else { '#93A197' }
    $fetched = ([datetime]$c.fetchedAt).ToLocalTime()
    $ui.VidInfo.Text = "$(($ch | ForEach-Object name) -join ', ') · checked $(Format-VideoWhen $fetched.ToUniversalTime().ToString('o')), every $VideoMaxAgeHours h" +
        $(if ($c.error) { " · last check failed" })
    $ui.VidInfo.ToolTip = if ($c.error) { $c.error } else { $null }
    if ($script:view -eq 'home') { Set-VideosSeen }
}

function Show-FeaturedVideo($v) {
    $isNewest = $script:videos -and $v.Id -eq $script:videos.videos[0].Id
    $ui.VodLabel.Text = if ($isNewest) { 'VIDEO OF THE DAY' } else { 'NOW SHOWING' }
    $ui.VodTitle.Text = $v.Title
    $ui.VodMeta.Text = "$($v.Channel) · $(Format-VideoWhen $v.Published) · $('{0:N0}' -f [long]$v.Views) views"
    if ($script:posterId -ne $v.Id) {
        $script:posterId = $v.Id
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.UriSource = [Uri]"https://i.ytimg.com/vi/$($v.Id)/maxresdefault.jpg"; $bi.EndInit()
        $bi.Add_DownloadFailed({ $ui.VodImage.Source = New-Object Windows.Media.Imaging.BitmapImage ([Uri]"https://i.ytimg.com/vi/$($script:posterId)/hqdefault.jpg") })
        $ui.VodImage.Source = $bi
    }
}

# Picking a video from the list swaps it into the big player (and plays it if the player is already on).
function Select-Video($v) {
    $playing = $ui.PlayerHost.Visibility -eq 'Visible'
    $script:vodId = $v.Id
    Update-VideoTab
    if ($playing) { Start-Video } else { Stop-Video }
}

# Home is a page of its own: the sidebar's Home entry, or a build. Opening Home marks the videos as seen.
function Show-Home {
    if ($script:view -eq 'arcade') { Pause-Game }
    $script:view = 'home'
    $ui.HomeView.Visibility = 'Visible'; $ui.BuildView.Visibility = 'Collapsed'; $ui.ArcadeView.Visibility = 'Collapsed'
    $ui.HomeBd.Background = '#1C2620'; $ui.HomeMark.Visibility = 'Visible'
    $ui.ArcadeBd.Background = 'Transparent'; $ui.ArcadeMark.Visibility = 'Collapsed'
    if ($ui.List.SelectedItem) { $ui.List.SelectedItem = $null }
    Update-Clock; Update-Resume; Set-VideosSeen
    Update-RaceList; Start-RaceCheck
}

# Home's right-hand card: PortWatch's leaderboard or the channel's other videos (the choice is remembered).
function Set-HomeTab([string]$tab) {
    $race = $tab -ne 'videos'
    $ui.RacePane.Visibility = if ($race) { 'Visible' } else { 'Collapsed' }
    $ui.VideosPane.Visibility = if ($race) { 'Collapsed' } else { 'Visible' }
    $ui.BtnRaceRefresh.Visibility = if ($race) { 'Visible' } else { 'Collapsed' }
    $ui.BtnVidRefresh.Visibility = if ($race) { 'Collapsed' } else { 'Visible' }
    $ui.HomeTabRaceText.Foreground = if ($race) { '#E3E9E1' } else { '#64736A' }
    $ui.HomeTabVideosText.Foreground = if ($race) { '#64736A' } else { '#E3E9E1' }
    $ui.HomeTabRaceLine.Background = if ($race) { '#6E9F5E' } else { 'Transparent' }
    $ui.HomeTabVideosLine.Background = if ($race) { 'Transparent' } else { '#6E9F5E' }
    $t = if ($race) { 'race' } else { 'videos' }
    if ($script:lstate.homeTab -ne $t) { $script:lstate.homeTab = $t; try { Save-LState } catch { } }
}
function Show-Build {
    if ($script:view -eq 'home') { $script:vidBadgeSeen = $script:lstate.videosSeen; Pause-Video }
    if ($script:view -eq 'arcade') { Pause-Game }
    $script:view = 'build'
    $ui.HomeView.Visibility = 'Collapsed'; $ui.BuildView.Visibility = 'Visible'; $ui.ArcadeView.Visibility = 'Collapsed'
    $ui.HomeBd.Background = 'Transparent'; $ui.HomeMark.Visibility = 'Collapsed'
    $ui.ArcadeBd.Background = 'Transparent'; $ui.ArcadeMark.Visibility = 'Collapsed'
}
function Show-Arcade {
    if ($script:view -eq 'home') { $script:vidBadgeSeen = $script:lstate.videosSeen; Pause-Video }
    $script:view = 'arcade'
    $ui.HomeView.Visibility = 'Collapsed'; $ui.BuildView.Visibility = 'Collapsed'; $ui.ArcadeView.Visibility = 'Visible'
    $ui.HomeBd.Background = 'Transparent'; $ui.HomeMark.Visibility = 'Collapsed'
    $ui.ArcadeBd.Background = '#1C2620'; $ui.ArcadeMark.Visibility = 'Visible'
    if ($ui.List.SelectedItem) { $ui.List.SelectedItem = $null }
    if (-not $script:gameShown) { Open-Game $(if ($script:lstate.arcadeGame) { $script:lstate.arcadeGame } else { 'minesweeper' }) }
    else { Focus-Game }
    Update-ScoreBoard
}

function Set-VideosSeen {
    $c = $script:videos
    if (-not $c -or -not $c.videos) { return }
    $newest = [string]$c.videos[0].Published
    if ([string]$script:lstate.videosSeen -ne $newest) { $script:lstate.videosSeen = $newest; try { Save-LState } catch { } }
    $ui.HomeSub.Text = 'Videos and news'; $ui.HomeSub.Foreground = '#93A197'
}

function Update-Clock {
    $n = Get-Date
    $ui.ClockTime.Text = $n.ToString('t')
    $ui.ClockDate.Text = $n.ToString('dddd, d MMMM yyyy')
    $greet = if ($n.Hour -lt 5) { 'Up late' } elseif ($n.Hour -lt 12) { 'Good morning' } elseif ($n.Hour -lt 18) { 'Good afternoon' } else { 'Good evening' }
    $who = Get-PlayerName
    $ui.ClockNote.Text = if ($who -ne 'Player') { "$greet, $who." } else { "$greet." }   # the Arcade's "Playing as" name
}

# "Jump back in": the build you played last, with the console you last picked for it.
function Update-Resume {
    $best = $null
    foreach ($b in @($script:cfg.builds)) {
        $last = @(Get-Sessions $b) | Select-Object -Last 1
        if ($last -and (-not $best -or $last.End -gt $best.Last.End)) { $best = @{ Build = $b; Last = $last } }
    }
    if (-not $best) { $best = @{ Build = @($script:cfg.builds)[0]; Last = $null } }
    if (-not $best.Build) { $ui.ResumeCard.Visibility = 'Collapsed'; return }
    $b = $best.Build; $script:resumeBuild = $b
    $ui.ResumeCard.Visibility = 'Visible'
    $ui.ResumeName.Text = $b.name
    $total = (@(Get-Sessions $b) | Measure-Object Seconds -Sum).Sum
    $sum = Get-SaveSummary (Join-Path $b.folder 'data')
    $ui.ResumeInfo.Text = $(if ($best.Last) { "Last played $(Format-VideoWhen ([datetime]$best.Last.End).ToUniversalTime().ToString('o')) · $(Format-Duration $total) in total" } else { 'Not played yet' }) +
        $(if ($sum -and $sum.Mission) { "`n$($sum.Mission), $(Format-Progress $sum.Progress)" })
    $running = [bool](Get-ExeProcess $b)
    $ui.BtnResume.IsEnabled = -not $running -and (Test-Path (Join-Path $b.folder (Get-Prop $b 'exe' 'none.exe')))
    $ui.BtnResume.Content = if ($running) { 'Running' } else { '▶  Play' }
}

# ---- The video player: YouTube's own embedded player in a WebView2 (the Edge engine that ships with Windows) ----
$script:wv = $null; $script:wvReady = $false; $script:wvPending = $null
$script:playerDir = Join-Path $PSScriptRoot 'lib\player'

function Initialize-Player {
    if ($script:wv) { return $true }
    $lib = Join-Path $PSScriptRoot 'lib\webview2'
    try {
        if ($env:PATH -notlike "*$lib*") { $env:PATH = "$lib;$env:PATH" }
        Add-Type -Path (Join-Path $lib 'Microsoft.Web.WebView2.Core.dll')
        Add-Type -Path (Join-Path $lib 'Microsoft.Web.WebView2.Wpf.dll')
        $wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
        $cp = New-Object Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties
        $cp.UserDataFolder = Join-Path $PSScriptRoot 'webview-data'
        $cp.AdditionalBrowserArguments = '--autoplay-policy=no-user-gesture-required'
        $wv.CreationProperties = $cp
        $wv.DefaultBackgroundColor = [Drawing.Color]::Black
    } catch { $ui.Status.Text = "The built-in player could not start ($($_.Exception.Message)). Opening YouTube instead."; return $false }
    $wv.Add_CoreWebView2InitializationCompleted({ param($s, $e)
        if (-not $e.IsSuccess) { $ui.Status.Text = "The built-in player could not start: $($e.InitializationException.Message)"; return }
        $core = $script:wv.CoreWebView2
        $core.SetVirtualHostNameToFolderMapping('player.launcher.local', $script:playerDir, 'DenyCors')
        $core.Settings.AreDevToolsEnabled = $false; $core.Settings.AreDefaultContextMenusEnabled = $false
        $core.Settings.IsStatusBarEnabled = $false; $core.Settings.AreBrowserAcceleratorKeysEnabled = $false
        # Links inside the player (the YouTube logo, "Watch on YouTube", end screens) open in your browser, never in here.
        $core.Add_NewWindowRequested({ param($s2, $e2) $e2.Handled = $true; if ($e2.Uri -match '^https://(www\.)?(youtube\.com|youtu\.be)/') { Start-Process $e2.Uri } })
        $core.Add_NavigationStarting({ param($s2, $e2) if ($e2.Uri -notlike 'https://player.launcher.local/*' -and $e2.Uri -ne 'about:blank') { $e2.Cancel = $true } })
        $core.Add_ContainsFullScreenElementChanged({ Set-PlayerFullScreen $script:wv.CoreWebView2.ContainsFullScreenElement })
        $script:wvReady = $true
        if ($script:wvPending) { $u = $script:wvPending; $script:wvPending = $null; $core.Navigate($u) }
    })
    $script:wv = $wv
    $ui.PlayerHost.Child = $wv
    $null = $wv.EnsureCoreWebView2Async($null)
    $true
}

function Start-Video {
    $id = $script:vodId
    if (-not $id) { return }
    if (-not (Initialize-Player)) { Start-Process "https://www.youtube.com/watch?v=$id"; return }
    $ui.VodPoster.Visibility = 'Collapsed'; $ui.PlayerHost.Visibility = 'Visible'
    $url = "https://player.launcher.local/player.html?v=$id"
    if ($script:wvReady) { $script:wv.CoreWebView2.Navigate($url) } else { $script:wvPending = $url }
}
function Pause-Video {
    if ($script:wvReady -and $ui.PlayerHost.Visibility -eq 'Visible') { try { $null = $script:wv.CoreWebView2.ExecuteScriptAsync('pauseVideo()') } catch { } }
}
function Stop-Video {
    if ($script:wvReady) { try { $script:wv.CoreWebView2.Navigate('about:blank') } catch { } }
    $script:wvPending = $null
    $ui.PlayerHost.Visibility = 'Collapsed'; $ui.VodPoster.Visibility = 'Visible'
}

# Full screen (the button in the player, or double-click it): the player fills the whole window.
$script:fsSaved = $null
function Set-PlayerFullScreen([bool]$on) {
    if ($on -and -not $script:fsSaved) {
        $script:fsSaved = @{ State = $win.WindowState; Style = $win.WindowStyle }
        $ui.PlayerHost.Child = $null; $ui.FullHost.Child = $script:wv; $ui.FullHost.Visibility = 'Visible'
        $win.WindowStyle = 'None'; if ($win.WindowState -eq 'Maximized') { $win.WindowState = 'Normal' }; $win.WindowState = 'Maximized'
    } elseif (-not $on -and $script:fsSaved) {
        $ui.FullHost.Child = $null; $ui.FullHost.Visibility = 'Collapsed'; $ui.PlayerHost.Child = $script:wv
        $win.WindowStyle = $script:fsSaved.Style; $win.WindowState = $script:fsSaved.State; $script:fsSaved = $null
    }
}

# Keeps the player 16:9 beside its title: just over half the card's width, at most 400 px wide (full screen for more).
function Update-PlayerSize {
    $aw = $ui.PlayerArea.ActualWidth
    if ($aw -le 0) { return }
    $w = [math]::Floor([math]::Min(400, $aw * 0.56)); $h = [math]::Floor($w * 9 / 16)
    if ($ui.PlayerBox.Width -eq $w) { return }      # a size change below this card (the Friends list) needn't resize it
    $ui.PlayerBox.Width = $w; $ui.PlayerBox.Height = $h
    $ui.VodPoster.Clip = New-Object Windows.Media.RectangleGeometry ((New-Object Windows.Rect 0, 0, $w, $h), 10, 10)
}

# ---- Arcade: Minesweeper, Snake and Pong (lib\games, served as https://games.launcher.local/) ----
# A second WebView2 with the same data folder as the video player, so best scores (the pages' localStorage) are kept.
$script:gwv = $null; $script:gwvReady = $false; $script:gwvPending = $null; $script:gameShown = $null
$script:gamesDir = Join-Path $PSScriptRoot 'lib\games'
$script:gameButtons = @{ minesweeper = 'GameMines'; snake = 'GameSnake'; pong = 'GamePong' }

function Initialize-GameView {
    if ($script:gwv) { return $true }
    if ($script:noGameView) { $ui.GameNote.Text = '(the game shows here)'; return $false }   # snapshots: no message loop for WebView2
    $lib = Join-Path $PSScriptRoot 'lib\webview2'
    try {
        if ($env:PATH -notlike "*$lib*") { $env:PATH = "$lib;$env:PATH" }
        Add-Type -Path (Join-Path $lib 'Microsoft.Web.WebView2.Core.dll')
        Add-Type -Path (Join-Path $lib 'Microsoft.Web.WebView2.Wpf.dll')
        $wv = New-Object Microsoft.Web.WebView2.Wpf.WebView2
        $cp = New-Object Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties
        $cp.UserDataFolder = Join-Path $PSScriptRoot 'webview-data'
        $cp.AdditionalBrowserArguments = '--autoplay-policy=no-user-gesture-required'   # the same as the player's: both share one browser
        $wv.CreationProperties = $cp
        $wv.DefaultBackgroundColor = [Drawing.Color]::FromArgb(255, 0x14, 0x1C, 0x17)
    } catch { $ui.GameNote.Text = "The games could not start ($($_.Exception.Message))."; return $false }
    $wv.Add_CoreWebView2InitializationCompleted({ param($s, $e)
        if (-not $e.IsSuccess) { $ui.GameNote.Text = "The games could not start: $($e.InitializationException.Message)"; return }
        $core = $script:gwv.CoreWebView2
        $core.SetVirtualHostNameToFolderMapping('games.launcher.local', $script:gamesDir, 'DenyCors')
        $core.Settings.AreDevToolsEnabled = $false; $core.Settings.AreDefaultContextMenusEnabled = $false
        $core.Settings.IsStatusBarEnabled = $false; $core.Settings.AreBrowserAcceleratorKeysEnabled = $false
        $core.Settings.IsZoomControlEnabled = $false
        $core.Add_NewWindowRequested({ param($s2, $e2) $e2.Handled = $true })
        $core.Add_NavigationStarting({ param($s2, $e2) if ($e2.Uri -notlike 'https://games.launcher.local/*' -and $e2.Uri -ne 'about:blank') { $e2.Cancel = $true } })
        $core.Add_NavigationCompleted({ Focus-Game })
        # Finished rounds and difficulty changes from the games (only from the games' own pages).
        $core.Add_WebMessageReceived({ param($s2, $e2)
            try {
                if ($e2.Source -notlike 'https://games.launcher.local/*') { return }
                $m = $e2.WebMessageAsJson | ConvertFrom-Json
                if ($m.type -eq 'variant' -and $script:scoreVariants[[string]$m.game] -contains [string]$m.variant) { $script:scoreVariant[[string]$m.game] = [string]$m.variant; if ($m.game -eq $script:gameShown) { Update-ScoreBoard } }
                elseif ($m.type -eq 'score') { Add-Score $m }
            } catch { }
        })
        $script:gwvReady = $true
        if ($script:gwvPending) { $u = $script:gwvPending; $script:gwvPending = $null; $core.Navigate($u) }
    })
    $script:gwv = $wv
    $ui.GameHost.Child = $wv
    $null = $wv.EnsureCoreWebView2Async($null)
    $true
}

function Open-Game([string]$name) {
    if (-not $script:gameButtons.ContainsKey($name)) { $name = 'minesweeper' }
    foreach ($k in $script:gameButtons.Keys) {
        $b = $ui[$script:gameButtons[$k]]
        if ($k -eq $name) { $b.Background = '#2A3C2C'; $b.BorderBrush = '#6E9F5E' } else { $b.ClearValue([Windows.Controls.Control]::BackgroundProperty); $b.ClearValue([Windows.Controls.Control]::BorderBrushProperty) }
    }
    $script:gameShown = $name
    Update-ScoreBoard
    if ($script:lstate.arcadeGame -ne $name) { $script:lstate.arcadeGame = $name; try { Save-LState } catch { } }
    if (-not (Initialize-GameView)) { return }
    $url = "https://games.launcher.local/$name.html"
    if ($script:gwvReady) { $script:gwv.CoreWebView2.Navigate($url) } else { $script:gwvPending = $url }
}
function Focus-Game { if ($script:gwvReady -and $script:view -eq 'arcade') { try { [void]$script:gwv.Focus() } catch { } } }
function Pause-Game { if ($script:gwvReady) { try { $null = $script:gwv.CoreWebView2.ExecuteScriptAsync('window.pauseGame && pauseGame()') } catch { } } }

# ---- High scores: the games post each finished round to the launcher, which keeps the boards in scores.json ----
# Boards: minesweeper per difficulty (fastest clear), snake (most points), pong per difficulty (biggest winning margin).
$script:scoreFile = Join-Path $PSScriptRoot 'scores.json'
$script:scoreVariants = @{ minesweeper = @('easy', 'medium', 'hard'); pong = @('easy', 'normal', 'hard'); snake = @() }
$script:scoreVariant = @{ minesweeper = 'easy'; pong = 'normal'; snake = '' }
function Read-Scores {
    $list = New-Object Collections.ArrayList
    if (Test-Path $script:scoreFile) { try { foreach ($e in @(([IO.File]::ReadAllText($script:scoreFile) | ConvertFrom-Json).entries)) { if ($e) {
        # sent: yes (on the shared board), no (waiting to send), refused (the board turned it down). 'sending' left by a closed launcher is retried.
        if (-not $e.PSObject.Properties['sent'] -or $e.sent -eq 'sending') { $e | Add-Member -NotePropertyName sent -NotePropertyValue 'no' -Force }
        [void]$list.Add($e) } } } catch { } }
    , $list
}
function Save-Scores { [IO.File]::WriteAllText($script:scoreFile, ([pscustomobject]@{ entries = @($script:scores) } | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false)) }
$script:scores = Read-Scores

# The shared board ("arcade": { "online": <address> } in builds.json): a Cloudflare Worker (see the online folder).
# Scores go to it in the background; ones that cannot be sent wait in scores.json and go when it answers again.
# Only the game, difficulty, player name and score are sent.
function Get-ScoreUrl {
    $a = Get-Prop $script:cfg 'arcade' $null
    if ($a) { $u = [string](Get-Prop $a 'online' ''); if ($u -match '^https://[a-z0-9.-]+(/[\w./-]*)?$') { $u.TrimEnd('/') } }
}
$script:onlineBoards = @{}                                   # 'game|variant' -> @{ rows; at; error }
$script:scoreJobs = New-Object Collections.ArrayList
$script:scoreNext = [datetime]::MinValue
$script:scoreNetScript = {
    param($method, $url, $body)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    try {
        $p = @{ Uri = $url; TimeoutSec = 15; UseBasicParsing = $true; Headers = @{ 'User-Agent' = 'DresLauncher' } }
        if ($method -eq 'POST') { $p.Method = 'Post'; $p.ContentType = 'application/json; charset=utf-8'; $p.Body = [Text.Encoding]::UTF8.GetBytes($body) }
        @{ ok = $true; status = 200; data = (Invoke-RestMethod @p) }
    } catch { $st = 0; try { $st = [int]$_.Exception.Response.StatusCode } catch { }; @{ ok = $false; status = $st; error = $_.Exception.Message } }
}
function Start-ScoreNet($kind, $key, $method, $url, $body) {
    $ps = [powershell]::Create()
    [void]$ps.AddScript($script:scoreNetScript).AddArgument($method).AddArgument($url).AddArgument($body)
    [void]$script:scoreJobs.Add(@{ kind = $kind; key = $key; ps = $ps; handle = $ps.BeginInvoke() })
}
function Start-OnlineBoard([string]$key) {
    $u = Get-ScoreUrl; if (-not $u) { return }
    if (-not $script:onlineBoards[$key]) { $script:onlineBoards[$key] = @{ rows = $null; at = [datetime]::MinValue; error = '' } }
    if (@($script:scoreJobs | Where-Object { $_.kind -eq 'get' -and $_.key -eq $key }).Count) { $script:onlineBoards[$key].again = $true; return }   # ask again once that one is back
    $script:onlineBoards[$key].again = $false
    $script:onlineBoards[$key].asked = Get-Date
    $g, $v = $key -split '\|', 2
    Start-ScoreNet 'get' $key 'GET' "$u/scores?game=$g&variant=$v&limit=10" $null
}
function Send-PendingScores {
    $u = Get-ScoreUrl; if (-not $u -or $script:scoreNoSend) { return }
    foreach ($e in @($script:scores | Where-Object { $_.sent -eq 'no' } | Select-Object -First 5)) {    # the board takes 12 a minute from one PC
        $e.sent = 'sending'
        $body = [pscustomobject]@{ game = $e.game; variant = [string]$e.variant; name = $e.name; score = $e.score } | ConvertTo-Json -Compress
        Start-ScoreNet 'post' $e 'POST' "$u/scores" $body
    }
}
function Complete-ScoreJobs {
    $changed = $false
    foreach ($j in @($script:scoreJobs)) {
        if (-not $j.handle.IsCompleted) { continue }
        $r = $null; try { $r = @($j.ps.EndInvoke($j.handle)) | Select-Object -Last 1 } catch { }
        $j.ps.Dispose(); $script:scoreJobs.Remove($j)
        if ($j.kind -eq 'friends') {
            $script:friends.at = Get-Date
            if ($r -and $r.ok) { $script:friends.rows = @($r.data.players); $script:friends.now = [int64]$r.data.now; $script:friends.error = '' } else { $script:friends.error = 'unreachable' }
            Update-Friends; continue
        }
        if ($j.kind -eq 'act') {
            $script:friends.sendError = if ($r -and -not $r.ok -and $r.status -ge 400 -and $r.status -lt 500 -and $r.status -ne 429) { 'The service turned down your name.' } else { '' }
            if ($r -and $r.ok) { Start-FriendsGet }    # show yourself straight away
            continue
        }
        if ($j.kind -eq 'get') {
            $b = $script:onlineBoards[$j.key]; $b.at = Get-Date
            if ($r -and $r.ok) { $b.rows = @($r.data.scores); $b.error = '' } else { $b.error = 'unreachable' }    # keeps the last board it got
            if ($b.again) { Start-OnlineBoard $j.key }
        } else {
            $e = $j.key
            $e.sent = if ($r -and $r.ok) { 'yes' } elseif ($r -and $r.status -ge 400 -and $r.status -lt 500 -and $r.status -ne 429) { 'refused' } else { 'no' }
            if ($r -and -not $r.ok) { $script:scoreSendError = if ($e.sent -eq 'refused') { 'The shared board turned down a score (outside what the game allows, or a name it does not accept).' } else { '' } }
            try { Save-Scores } catch { }
            if ($e.sent -eq 'yes') { Start-OnlineBoard "$($e.game)|$($e.variant)" }
        }
        $changed = $true
    }
    if ($changed -and $script:view -eq 'arcade') { Update-ScoreBoard }
}
function Set-ScoreScope([string]$s) { $script:lstate.scoreScope = $s; try { Save-LState } catch { }; Update-ScoreBoard }

function Get-PlayerName { $n = ([string]$script:lstate.playerName).Trim(); if ($n) { $n } else { 'Player' } }

# ---- Friends (Home): who is playing what, through the same online service as the Arcade's board (/activity) ----
# While a game started here or elsewhere runs, the launcher says so every minute with your Arcade name and the build's
# name; once it closes, that it stopped. Nothing is sent without a name, or with the box unticked (which also takes
# you off the card).
$script:friends = @{ rows = $null; at = [datetime]::MinValue; now = 0; error = ''; sendError = '' }
$script:friendsNext = [datetime]::MinValue
$script:actNext = [datetime]::MinValue
$script:actBuild = ''
function Test-ShareActivity { (Get-Prop $script:lstate 'shareActivity' 'on') -ne 'off' -and (Get-PlayerName) -ne 'Player' }
function Start-FriendsGet {
    $u = Get-ScoreUrl; if (-not $u) { return }
    if (@($script:scoreJobs | Where-Object { $_.kind -eq 'friends' }).Count) { return }
    $script:friendsNext = (Get-Date).AddSeconds(60)
    Start-ScoreNet 'friends' $null 'GET' "$u/activity" $null
}
function Send-Activity([string]$build, [bool]$playing) {
    $u = Get-ScoreUrl; if (-not $u -or $script:scoreNoSend -or -not (Test-ShareActivity) -or -not $build) { return }
    $body = [pscustomobject]@{ name = (Get-PlayerName); build = $build; playing = $playing } | ConvertTo-Json -Compress
    Start-ScoreNet 'act' $null 'POST' "$u/activity" $body
}
function Format-Ago([int64]$secs) {
    if ($secs -lt 90) { 'just now' } elseif ($secs -lt 3600) { "$([math]::Round($secs / 60)) min ago" }
    elseif ($secs -lt 86400) { "$([math]::Round($secs / 3600)) h ago" } else { "$([math]::Round($secs / 86400)) d ago" }
}
function Update-Friends {
    $u = Get-ScoreUrl
    $ui.FriendsCard.Visibility = if ($u) { 'Visible' } else { 'Collapsed' }
    if (-not $u) { return }
    $me = (Get-PlayerName).ToLowerInvariant()
    $now = if ($script:friends.now) { $script:friends.now + [int64]((Get-Date) - $script:friends.at).TotalSeconds } else { [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
    $rows = foreach ($p in @($script:friends.rows | Where-Object { $_ })) {
        $mine = "$($p.name)".ToLowerInvariant() -eq $me
        $mins = [math]::Max(1, [math]::Round(($now - [int64]$p.since) / 60))
        [pscustomobject]@{
            Name = "$($p.name)$(if ($mine) { '  (you)' })"
            Doing = if ($p.playing) { "Playing $($p.build)" } else { "Played $($p.build)" }
            DoingColor = if ($p.playing) { '#86B86F' } else { '#93A197' }
            When = if ($p.playing) { if ($mins -lt 60) { "$mins min" } else { "$([math]::Floor($mins / 60)) h $($mins % 60) min" } } else { Format-Ago ($now - [int64]$p.seen) }
            Dot = if ($p.playing) { '#7FC46A' } else { '#3A4A40' }
            RowBg = if ($mine) { '#1F2B23' } else { 'Transparent' }
        }
    }
    $ui.FriendList.ItemsSource = @($rows)
    $ui.FriendsShare.IsChecked = (Get-Prop $script:lstate 'shareActivity' 'on') -ne 'off'
    $notes = @()
    if (-not $script:friends.rows -and $script:friends.at -eq [datetime]::MinValue) { $notes += 'Checking who is playing...' }
    elseif (-not @($rows).Count) { $notes += 'Nobody has played in the last two weeks.' }
    $playing = @($script:friends.rows | Where-Object { $_.playing }).Count
    if ($playing) { $notes += "$playing playing now." }
    if ($script:friends.error) { $notes += "Couldn't reach the service just now; showing the last list." }
    if ((Get-PlayerName) -eq 'Player') { $notes += 'Set your name under "Playing as" in the Arcade to show up here.' }
    elseif ((Get-Prop $script:lstate 'shareActivity' 'on') -eq 'off') { $notes += "You're hidden: friends don't see what you play." }
    if ($script:friends.sendError) { $notes += $script:friends.sendError }
    $ui.FriendsInfo.Text = $notes -join ' '
}
# The game that runs now (from the 2-second timer): tell the service when it starts, every minute, and when it stops.
function Update-Activity([string]$runningBuild) {
    if ($runningBuild -ne $script:actBuild) {
        if ($script:actBuild) { Send-Activity $script:actBuild $false }
        $script:actBuild = $runningBuild; $script:actNext = [datetime]::MinValue
    }
    if ($script:actBuild -and (Get-Date) -gt $script:actNext) { $script:actNext = (Get-Date).AddSeconds(60); Send-Activity $script:actBuild $true }
}
function Save-PlayerName {
    $n = ($ui.PlayerName.Text -replace '[^A-Za-z0-9_ .\-]', '').Trim().TrimStart(' .-')
    if ($n.Length -gt 16) { $n = $n.Substring(0, 16) }
    if (-not $n) { $n = 'Player' }
    $ui.PlayerName.Text = $n
    if ($script:lstate.playerName -ne $n) {
        $old = Get-PlayerName
        if ($old -ne 'Player') { Hide-Activity $old }    # the old name leaves the Friends card
        $script:lstate.playerName = $n; try { Save-LState } catch { }; Update-ScoreBoard
        $script:actNext = [datetime]::MinValue; Update-Friends
    }
}
function Hide-Activity([string]$name) {
    $u = Get-ScoreUrl; if (-not $u -or $script:scoreNoSend) { return }
    Start-ScoreNet 'act' $null 'POST' "$u/activity" ([pscustomobject]@{ name = $name; hide = $true } | ConvertTo-Json -Compress)
}
function Get-Board([string]$game, [string]$variant) {
    $rows = @($script:scores | Where-Object { $_.game -eq $game -and [string]$_.variant -eq $variant })
    if ($game -eq 'minesweeper') { $rows | Sort-Object @{ e = { [double]$_.score } }, @{ e = 'at' } }
    else { $rows | Sort-Object @{ e = { [double]$_.score }; Descending = $true }, @{ e = 'at' } }
}
function Add-Score($m) {
    $game = [string]$m.game
    if (-not $script:scoreVariants.ContainsKey($game)) { return }
    $variant = [string]$m.variant
    if ($script:scoreVariants[$game] -and $script:scoreVariants[$game] -notcontains $variant) { return }
    if (-not $script:scoreVariants[$game]) { $variant = '' }
    $score = [double]$m.score
    if ($score -le 0 -or $score -gt 100000) { return }
    $e = [pscustomobject]@{ game = $game; variant = $variant; name = (Get-PlayerName); score = $score; at = (Get-Date).ToUniversalTime().ToString('o')
                            detail = [string]$m.detail; sent = 'no' }
    [void]$script:scores.Add($e)
    # Keep the best 50 of each board.
    $keep = New-Object Collections.ArrayList
    foreach ($g in $script:scores | Group-Object { "$($_.game)|$($_.variant)" }) {
        $first = $g.Group[0]; foreach ($x in @(Get-Board $first.game ([string]$first.variant) | Select-Object -First 50)) { [void]$keep.Add($x) }
    }
    $script:scores = $keep
    Save-Scores
    $script:scoreVariant[$game] = $variant
    $script:lastScore = $e
    Send-PendingScores
    Update-ScoreBoard
}
function Set-ScoreVariant([int]$i) {
    $g = $script:gameShown; $v = @($script:scoreVariants[$g])
    if ($i -lt $v.Count) { $script:scoreVariant[$g] = $v[$i]; Update-ScoreBoard }
}
function Format-Score($game, $e) {
    switch ($game) {
        'minesweeper' { '{0:0.0} s' -f [double]$e.score }
        'pong' { if ($e.detail) { $e.detail } else { "+$($e.score)" } }
        default { '{0:N0}' -f [double]$e.score }
    }
}
function Update-ScoreBoard {
    $g = $script:gameShown; if (-not $g) { return }
    $v = [string]$script:scoreVariant[$g]
    $names = @{ minesweeper = 'Minesweeper: fastest clears'; snake = 'Snake: most points'; pong = 'Pong: biggest wins against the computer' }
    $ui.ScoreSub.Text = $names[$g]
    $vars = @($script:scoreVariants[$g])
    $ui.ScoreVariants.Visibility = if ($vars) { 'Visible' } else { 'Collapsed' }
    if ($vars) {
        $ui.ScoreMedium.Content = if ($g -eq 'pong') { 'Normal' } else { 'Medium' }
        $btns = $ui.ScoreEasy, $ui.ScoreMedium, $ui.ScoreHard
        for ($i = 0; $i -lt 3; $i++) {
            if ($vars[$i] -eq $v) { $btns[$i].Background = '#2A3C2C'; $btns[$i].BorderBrush = '#6E9F5E' }
            else { $btns[$i].ClearValue([Windows.Controls.Control]::BackgroundProperty); $btns[$i].ClearValue([Windows.Controls.Control]::BorderBrushProperty) }
        }
    }
    $me = Get-PlayerName; $rank = 0
    $url = Get-ScoreUrl
    $online = $url -and $script:lstate.scoreScope -ne 'local'
    $ui.ScoreScope.Visibility = if ($url) { 'Visible' } else { 'Collapsed' }
    foreach ($p in @(@($ui.ScoreOnline, $online), @($ui.ScoreLocal, -not $online))) {
        if ($p[1]) { $p[0].Background = '#2A3C2C'; $p[0].BorderBrush = '#6E9F5E' }
        else { $p[0].ClearValue([Windows.Controls.Control]::BackgroundProperty); $p[0].ClearValue([Windows.Controls.Control]::BorderBrushProperty) }
    }
    $last = $script:lastScore
    if ($online) {
        $key = "$g|$v"; $b = $script:onlineBoards[$key]
        if (-not $b -or (((Get-Date) - $b.at).TotalSeconds -gt 60 -and ((Get-Date) - $b.asked).TotalSeconds -gt 20)) { Start-OnlineBoard $key; $b = $script:onlineBoards[$key] }
        $src = @($b.rows | Where-Object { $_ })
    } else { $src = @(Get-Board $g $v | Select-Object -First 10) }
    $rows = foreach ($e in $src) {
        $rank++
        $isNew = $last -and $(if ($online) { $last.sent -eq 'yes' -and $e.name -eq $last.name -and [double]$e.score -eq [double]$last.score -and $last.game -eq $g -and [string]$last.variant -eq $v } else { $e.at -eq $last.at })
        [pscustomobject]@{ Rank = $rank; Name = $e.name; Score = (Format-Score $g $e)
            When = $(Format-VideoWhen $e.at) + $(if ($isNew) { '  · just now' })
            RankColor = switch ($rank) { 1 { '#D8B878' } 2 { '#C3CEC4' } 3 { '#C08A5A' } default { '#64736A' } }
            YouVis = $(if ($e.name -eq $me) { 'Visible' } else { 'Collapsed' })
            RowBg = $(if ($isNew) { '#2A3C2C' } elseif ($e.name -eq $me) { '#1A231E' } else { 'Transparent' }) }
    }
    $ui.ScoreList.ItemsSource = @($rows)
    $ui.ScoreEmpty.Text = if ($rows) { '' }
        elseif ($online -and -not $b.rows -and $b.error) { "Can't reach the shared board right now.`nYour scores are kept here and sent when it's back." }
        elseif ($online -and $null -eq $b.rows) { 'Loading the shared board...' }
        elseif ($online) { "No scores yet.`nFinish a round to be first on the board." }
        else { "No scores yet.`nFinish a round and it goes on the board." }
    $waiting = @($script:scores | Where-Object { $_.sent -eq 'no' -or $_.sent -eq 'sending' }).Count
    $ui.ScoreNote.Text = if (-not $url) { 'Scores are kept on this PC (scores.json).' }
        elseif ($online) {
            'Everyone using Dre''s Launcher: each player''s best.' +
            $(if ($b.error -and $b.rows) { ' Showing the last board it got; the shared board is not answering.' }) +
            $(if ($waiting) { " $waiting score(s) waiting to send." }) +
            $(if ($script:scoreSendError) { " $script:scoreSendError" }) +
            $(if ($me -eq 'Player') { ' Set your name below so friends can tell it''s you.' })
        }
        else { 'Every round played on this PC (scores.json). Each one also goes to the shared board.' }
}

# PortWatch's leaderboard, fetched in the background (race-cache.json decides whether to ask PortWatch again).
$script:raceJob = $null; $script:race = Read-RaceCache; $script:raceNext = [datetime]::MinValue
function Start-RaceCheck([switch]$Force) {
    if ($script:raceJob) { return }
    if (-not $Force -and (Get-Date) -lt $script:raceNext) { return }
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($common, $force) . $common; Update-RaceCache -Force:$force | ConvertTo-Json -Depth 4 }).AddArgument((Join-Path $PSScriptRoot 'lib\Common.ps1')).AddArgument([bool]$Force)
    $script:raceJob = @{ ps = $ps; handle = $ps.BeginInvoke() }
    $script:raceNext = (Get-Date).AddMinutes(10)
    $ui.RaceInfo.Text = 'Asking PortWatch for the latest scores...'
}
function Complete-RaceCheck {
    if (-not $script:raceJob -or -not $script:raceJob.handle.IsCompleted) { return }
    try { $json = $script:raceJob.ps.EndInvoke($script:raceJob.handle) | Select-Object -Last 1; if ($json) { $script:race = "$json" | ConvertFrom-Json } } catch { }
    $script:raceJob.ps.Dispose(); $script:raceJob = $null
    Update-RaceList
}
function Update-RaceList {
    $r = $script:race
    $mine = @($script:cfg.builds | ForEach-Object { ([string]$_.repo).ToLower() })
    $script:raceUrls = New-Object Collections.Generic.HashSet[string]
    $rank = 0
    $rows = foreach ($b in @($r.builds | Select-Object -First 15)) {
        $rank++
        $isMine = $b.repo -and $mine -contains $b.repo.ToLower()
        $fps = if ($b.fpsLo) { ' · {0:0}–{1:0} fps' -f $b.fpsLo, $b.fpsHi } else { '' }
        $stage = if ($b.reached) { (Get-Culture).TextInfo.ToTitleCase($b.reached) } else { '' }
        # What it runs on: systems first (green), then card brands (grey).
        $chips = @(@($b.systems) | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Text = $(if (@($b.systems).Count -eq 1) { "$_ only" } else { $_ }); Bg = '#1F2E24'; Edge = '#35513E'; Fg = '#A6D48F' } }) +
                 @(@($b.gpus) | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Text = $_; Bg = '#1A211D'; Edge = '#2A3830'; Fg = '#C3CEC4' } })
        # Where its code is, the way PortWatch links it: GitHub (owner/name), another Git host (host/owner/name) or Radicle.
        $url = ''; $link = ''
        if ($b.repo -match '^[\w.-]+/[\w.-]+$') { $url = "https://github.com/$($b.repo)"; $link = "github.com/$($b.repo)" }
        elseif ($b.repo -match '^[a-z0-9-]+(\.[a-z0-9-]+)+/[\w.-]+/[\w.-]+$') { $url = "https://$($b.repo)"; $link = $b.repo }
        elseif ($b.repo -match '^rad:(z[1-9A-HJ-NP-Za-km-z]{10,80})(@([a-z0-9.-]+))?$') {
            $url = if ($Matches[3]) { "https://radicle.network/nodes/$($Matches[3].ToLower())/rad:$($Matches[1])" } else { "https://radicle.network/rad:$($Matches[1])" }
            $link = 'Radicle (radicle.network)'
        }
        if ($url) { [void]$script:raceUrls.Add($url) }
        [pscustomobject]@{
            Chips = $chips; Url = $url; Link = $(if ($url) { "$link  ↗" } else { 'No code link on PortWatch' }); LinkVis = 'Visible'
            LinkColor = $(if ($url) { '#86B86F' } else { '#64736A' })
            Rank = $rank; Name = $b.name; Score = ('{0:0.#}%' -f $b.score); Repo = $b.repo
            RankColor = switch ($rank) { 1 { '#D8B878' } 2 { '#C3CEC4' } 3 { '#C08A5A' } default { '#64736A' } }
            Meta = "$stage · $('{0:N0}' -f $b.testers) testers$fps"
            BarFrac = [double]([math]::Max(0, [math]::Min(100, $b.score)) / 100)
            BarColor = if ($isMine) { '#86B86F' } else { '#4F6F58' }
            RowBg = if ($isMine) { '#1F2B23' } else { 'Transparent' }
            MineVis = if ($isMine) { 'Visible' } else { 'Collapsed' }
        }
    }
    $ui.RaceList.ItemsSource = @($rows)
    $info = if (-not $r -or -not $r.builds) { 'No scores yet.' }
            else { "Scored $(Format-VideoWhen $r.updated) · $('{0:N0}' -f $r.totals.testers) testers, $('{0:N0}' -f $r.totals.reports) reports" }
    if ($r -and $r.error) { $info += "`nCouldn't reach PortWatch just now; showing the last scores." }
    if (-not $script:raceJob) { $ui.RaceInfo.Text = $info }
}

function Start-PlayFile($b, [string]$spec) {
    $file, $rest = $spec -split ' ', 2
    $path = Join-Path $b.folder $file
    if (-not (Test-Path $path)) { throw "$path is missing." }
    $other = @($script:cfg.builds | Where-Object { $_.name -ne $b.name -and (Get-ExeProcess $_) }) | Select-Object -First 1
    if ($other) { throw "$($other.name) is running. Close it first: builds can share one shader cache, so only one game runs at a time." }
    $p = @{ FilePath = $path; WorkingDirectory = $b.folder }
    if ($rest) { $p.ArgumentList = $rest }
    Pause-Video; Pause-Game
    if (Get-AiProcess) { Stop-Ai 'Stopped to free memory for the game'; $aiNote = ' The AI was stopped to free memory for the game.' } else { $aiNote = '' }
    # Games started here follow the control file, so Join server can reach them while they run.
    $env:LARP_CONTROL = $script:GameControlFile
    $script:controlSince = Get-Date
    Start-Process @p
    $ui.Status.Text = "Started $($b.name)$(if ($spec -match '-SeriesX|series-x') { ' as Series X' } else { ' as Series S' })$(if ($spec -match '-NoMods') { ', mods off' }). The first start after an install or update rebuilds shaders (can take 20 minutes).$aiNote"
}

function Start-UpdateWindow($b, [string[]]$extra) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$updateScript`"", '-Name', "`"$($b.name)`"") + $extra
    $procs[$b.name] = Start-Process powershell -ArgumentList $a -PassThru
    $ui.Status.Text = "Working on $($b.name) in its own window. This list refreshes when it finishes."
    Update-List
}

function Invoke-Safe([scriptblock]$sb) {
    try { & $sb } catch { [Windows.MessageBox]::Show($win, $_.Exception.Message, "Dre's Launcher", 'OK', 'Error') | Out-Null }
}

$ui.List.Add_SelectionChanged({ if ($ui.List.SelectedItem) { Show-Build }; Update-Details })
$ui.BtnCheck.Add_Click({ Start-Check })
$ui.BtnPortWatch.Add_Click({ Invoke-Safe { Start-Process 'https://portwatch-vi.xyz/' } })
$ui.BtnLauncherFolder.Add_Click({ Invoke-Safe { Start-Process explorer.exe -ArgumentList "`"$PSScriptRoot`"" } })

# Multiplayer server ("server" in builds.json): one button that starts it in its own console window
# (type `invite` there for the code) and stops it again. Hidden when no server is set up.
function Get-ServerSpec { $s = Get-Prop $script:cfg 'server' $null; if ($s -and (Get-Prop $s 'exe' '') -and (Test-Path $s.exe)) { $s } }
function Get-ServerProcess($s) { Get-Process ([IO.Path]::GetFileNameWithoutExtension($s.exe)) -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $s.exe } | Select-Object -First 1 }
function Update-ServerButton {
    $s = Get-ServerSpec
    if (-not $s) { $ui.BtnServer.Visibility = 'Collapsed'; return }
    $ui.BtnServer.Visibility = 'Visible'
    $name = Get-Prop $s 'name' 'server'
    if (Get-ServerProcess $s) {
        $ui.ServerText.Text = 'Stop server (running)'; $ui.ServerDot.Fill = '#7FC46A'
        $ui.BtnServer.ToolTip = "$name is running. Copy invite code gives you the code to send friends. Click to stop it."
    } else {
        $ui.ServerText.Text = 'Start server'; $ui.ServerDot.Fill = '#5A665E'
        $ui.BtnServer.ToolTip = "Starts $name ($($s.exe)) in its own window"
    }
}
# Copy invite code (the host) and Join server (anyone with a FasterMP build): see Common.ps1 for FasterMP's rules.
$script:controlSince = $null
function Update-JoinButtons {
    $s = Get-ServerSpec
    $ui.BtnInvite.Visibility = if ($s -and (Get-ServerInviteCode $s.exe)) { 'Visible' } else { 'Collapsed' }
    $ui.BtnInvite.ToolTip = 'Copies the code friends type to join your server. It holds no internet address; anyone who has it can join while the server runs.'
    $fmp = @($script:cfg.builds | Where-Object { Test-FasterMp $_ })
    $ui.BtnJoin.Visibility = if ($fmp) { 'Visible' } else { 'Collapsed' }
    $code = Get-Prop $script:lstate 'joinCode' ''
    $ui.BtnJoin.ToolTip = "Starts $(if ($fmp) { $fmp[0].name } else { 'your FasterMP build' }) and joins $(if ($code) { $code } else { 'a server by its invite code' }). Already playing? It joins from the game."
}
function Get-JoinBuild {
    $sel = if ($ui.List.SelectedItem) { $ui.List.SelectedItem.Build }
    if ($sel -and (Test-FasterMp $sel)) { return $sel }
    $running = $script:cfg.builds | Where-Object { (Test-FasterMp $_) -and (Get-ExeProcess $_) } | Select-Object -First 1
    if ($running) { return $running }
    $script:cfg.builds | Where-Object { Test-FasterMp $_ } | Select-Object -First 1
}
$ui.BtnInvite.Add_Click({ Invoke-Safe {
    $s = Get-ServerSpec; if (-not $s) { return }
    $code = Get-ServerInviteCode $s.exe
    if (-not $code) { throw 'The server has no certificate yet. Start it once, then try again.' }
    [Windows.Clipboard]::SetText($code)
    $toml = Join-Path (Split-Path $s.exe) 'server.toml'
    $who = if ((Test-Path $toml) -and ((Get-Content $toml) -match '^\s*who\s*=\s*"(\w+)"')) { $Matches[1] } else { '' }
    $ui.Status.Text = "Copied $code. Friends paste it into Join server in their launcher (or type connect $code in the game's F9 console)." +
        $(if ($who -eq 'home') { " Your server only lets in people in your home now: type 'who friends' in its window first." } else { '' })
} })
$ui.BtnJoin.Add_Click({ Invoke-Safe {
    $b = Get-JoinBuild
    if (-not $b) { throw "No build has FasterMP. Add it to a build in the Mods tab (from GitHub: traidy2222/FasterMP)." }
    $other = $script:cfg.builds | Where-Object { $_.name -ne $b.name -and (Get-ExeProcess $_) } | Select-Object -First 1
    if ($other) { throw "$($other.name) is running without FasterMP. Close it first." }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $saved = Get-Prop $script:lstate 'joinCode' ''
    $typed = [Microsoft.VisualBasic.Interaction]::InputBox("Invite code of the server to join, from the friend who runs it (sixm-xxxx-xxxx-xxxx):", 'Join server', $saved)
    if (-not $typed) { return }
    $code = Read-InviteCode $typed
    if (-not $code) { throw "'$typed' isn't an invite code. They look like sixm-1a2b-3c4d-5e6f: ask your friend to click Copy invite code (or type invite in the server's window)." }
    $script:lstate.joinCode = $code; Save-LState; Update-JoinButtons
    $p = Get-ExeProcess $b
    if ($p) {
        if ($script:controlSince -and $p.StartTime -ge $script:controlSince.AddSeconds(-5)) {
            Send-FasterMpCommand "connect $code"
            $ui.Status.Text = "Sent to $($b.name): joining $code. You need to be in free roam (not a menu or story mode)."
        } else {
            [Windows.Clipboard]::SetText("connect $code")
            [Windows.MessageBox]::Show($win, "$($b.name) wasn't started from this launcher, so it can't be told to join.`n`nIn the game, press F9 and paste (Ctrl+V): connect $code`n`nIt's on the clipboard. Next time, start the game with Join server or Play here and it joins by itself.", 'Join server', 'OK', 'Information') | Out-Null
        }
        return
    }
    $auto = Set-FasterMpStartJoin $code
    Start-PlayFile $b (Get-PlaySpec $b)
    $ui.Status.Text = if ($auto) { "Starting $($b.name). FasterMP joins $code by itself once the world is up." }
                      else { "Starting $($b.name). FasterMP's 'join the last server at start' is off in its settings: once you're in free roam, click Join server again." }
    Update-List
} })
$ui.BtnServer.Add_Click({ Invoke-Safe {
    $s = Get-ServerSpec; if (-not $s) { return }
    $name = Get-Prop $s 'name' 'the server'
    $p = Get-ServerProcess $s
    if ($p) {
        if ([Windows.MessageBox]::Show($win, "Stop $($name)? Anyone playing on it is dropped.", 'Server', 'YesNo', 'Question') -ne 'Yes') { return }
        Stop-Process -Id $p.Id
    } else {
        $vpn = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and $_.InterfaceDescription -match 'WireGuard|Proton|TAP-|OpenVPN|Wintun' }
        if ($vpn -and [Windows.MessageBox]::Show($win, "A VPN is connected ($($vpn[0].Name)). While it is on, friends outside your home can't reach the server and its invite code points at the VPN.`n`nStart it anyway?", 'Server', 'YesNo', 'Warning') -ne 'Yes') { return }
        Start-Process $s.exe -WorkingDirectory (Split-Path $s.exe)
        $ui.Status.Text = "$name started in its own window. Copy invite code gives you the code to send friends."
    }
    Start-Sleep -Milliseconds 600
    Update-ServerButton; Update-JoinButtons
} })
function Get-PlaySpec($b) { if ($ui.ConX.IsChecked -and (Get-Prop $b 'playSeriesX' '')) { Get-Prop $b 'playSeriesX' } else { Get-Prop $b 'play' } }
$ui.BtnPlay.Add_Click({ Invoke-Safe { $b = $ui.List.SelectedItem.Build; Start-PlayFile $b (Get-PlaySpec $b); Update-List } })
$ui.BtnMore.Add_Click({ $ui.MorePop.IsOpen = -not $ui.MorePop.IsOpen })
foreach ($n in 'BtnFolder', 'BtnLog', 'BtnReport', 'BtnRemove', 'BtnUninstall') { $ui[$n].Add_Click({ $ui.MorePop.IsOpen = $false }) }
$saveConsole = {
    if ($script:settingConsole -or -not $ui.List.SelectedItem) { return }
    $script:lstate.console[$ui.List.SelectedItem.Name] = $(if ($ui.ConX.IsChecked) { 'X' } else { 'S' })
    try { Save-LState } catch { }
}
$ui.ConS.Add_Checked($saveConsole); $ui.ConX.Add_Checked($saveConsole)
$ui.BtnProblemClose.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    $script:lstate.dismissed[$b.name] = $probCache[$b.name].key
    Save-LState
    Update-List
} })
$ui.ModList.Add_SelectionChanged({ Update-ModButtons })
$ui.SaveList.Add_SelectionChanged({ Update-SaveButtons })

$ui.BtnSaveLoad.Add_Click({ Invoke-Safe {
    $s = $ui.SaveList.SelectedItem; $b = $s.Build
    $keep = [bool]$ui.SaveKeepSettings.IsChecked
    $msg = "Load '$($s.Name)' into $($b.name)?`n`n$(if ($s.Mission) { "Mission: $($s.Mission) ($($s.Story) of the story)`n" })Last saved: $($s.Played), $($s.Slots) save slot(s).`n`n$($b.name)'s current saves are replaced. They are copied into the save library first, so you can load them back.$(if ($keep) { "`n`n$($b.name) keeps its own in-game settings." } else { "`n`nThe in-game settings come from the loaded set too." })"
    if ([Windows.MessageBox]::Show($win, $msg, 'Load saves', 'YesNo', 'Question') -ne 'Yes') { return }
    $win.Cursor = 'Wait'
    try { $bk = Import-SaveSet $b $s.Source $keep } finally { $win.Cursor = $null }
    $ui.Status.Text = "Loaded '$($s.Name)' into $($b.name)." + $(if ($bk) { " Its previous saves were copied to the library ($(Split-Path -Leaf $bk))." } else { '' })
    Update-SaveList
} })

$ui.BtnSaveCopy.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    if (Test-BuildRunning $b) { [Windows.MessageBox]::Show($win, "$($b.name) is running, so a save may be half-written. Save in the game first; the copy is taken now.", 'Save a copy', 'OK', 'Information') | Out-Null }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $name = [Microsoft.VisualBasic.Interaction]::InputBox("Name for this copy of $($b.name)'s saves:", 'Save a copy', "$($b.name) $(Get-Date -Format 'yyyy-MM-dd HH.mm')")
    if (-not $name.Trim()) { return }
    $dir = Save-SaveCopy $b $name.Trim()
    $ui.Status.Text = "Copied $($b.name)'s saves to the library as '$($name.Trim())'."
    Update-SaveList
} })

$ui.BtnSaveDelete.Add_Click({ Invoke-Safe {
    $s = $ui.SaveList.SelectedItem
    if ([Windows.MessageBox]::Show($win, "Delete the copy '$($s.Name)' from the save library?`n`nIt goes to the Recycle Bin. No build's current saves change.", 'Delete copy', 'YesNo', 'Question') -ne 'Yes') { return }
    Remove-SaveCopy $s.Source
    $ui.Status.Text = "Deleted '$($s.Name)' (in the Recycle Bin)."
    Update-SaveList
} })

$ui.BtnSaveFolder.Add_Click({ Invoke-Safe { New-Item -ItemType Directory -Force $SaveLibrary | Out-Null; Start-Process explorer.exe $SaveLibrary } })

# Saves from outside the launcher: pick a folder, the launcher finds the saves in it and copies them into the
# library. Loading them into a build is then the usual "Load into this build" (which backs up first).
$ui.BtnSaveImport.Add_Click({ Invoke-Safe {
    Add-Type -AssemblyName System.Windows.Forms
    $fb = New-Object Windows.Forms.FolderBrowserDialog
    $fb.Description = "Pick the folder of the build your saves are in (the folder with its .exe), or its data folder. It's only read: nothing in it changes."
    $fb.ShowNewFolderButton = $false
    if ($fb.ShowDialog() -ne 'OK') { return }
    $win.Cursor = 'Wait'
    try { $found = @(Find-SaveData $fb.SelectedPath) } finally { $win.Cursor = $null }
    if (-not $found) {
        [Windows.MessageBox]::Show($win, "No saves found in $($fb.SelectedPath).`n`nThe launcher looks for the game's save folders (data\<title id>\saves, like VODKA keeps them) up to 5 folders deep. If this build keeps its saves somewhere else, pick that folder instead.", 'Import saves', 'OK', 'Information') | Out-Null
        return
    }
    $f = $found[0]; $s = $f.Summary
    $more = if ($found.Count -gt 1) { "`n`n(This folder has $($found.Count) sets of saves, like backups. This is the newest one; pick a deeper folder to import another.)" } else { '' }
    $leaf = Split-Path -Leaf $fb.SelectedPath; if ($leaf -in 'data', 'saves') { $leaf = Split-Path -Leaf (Split-Path $fb.SelectedPath) }
    $msg = "Found saves in:`n$($f.Root)`n`n$(if ($s.Mission) { "Mission: $($s.Mission) ($(Format-Progress $s.Progress) of the story)`n" })Last saved: $(Format-When $s.LastPlayed), $($s.Slots) save slot(s), $($s.SizeMB) MB.$more`n`nCopy them into the save library?"
    if ([Windows.MessageBox]::Show($win, $msg, 'Import saves', 'YesNo', 'Question') -ne 'Yes') { return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $name = [Microsoft.VisualBasic.Interaction]::InputBox('Name for the imported saves:', 'Import saves', "Imported from $leaf")
    if (-not $name.Trim()) { return }
    $win.Cursor = 'Wait'
    try { $dir = Import-SaveFolder $f.Root $name.Trim() $leaf } finally { $win.Cursor = $null }
    Update-SaveList
    $ui.SaveList.SelectedItem = @($ui.SaveList.ItemsSource) | Where-Object { $_.Source.Path -eq $dir } | Select-Object -First 1
    $ui.Status.Text = "Imported '$($name.Trim())' into the save library. To play it, select it and click ""Load into this build""."
} })

function Start-ModWindow($b, [string[]]$extra) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$modScript`"", '-Build', "`"$($b.name)`"") + $extra
    $procs[$b.name] = Start-Process powershell -ArgumentList $a -PassThru
    $ui.Status.Text = "Working on a mod for $($b.name) in its own window. The list refreshes when it finishes."
    Update-List
}

$modWarning = "Mods run their own code on your PC, with access to your files. Add only mods from people you trust."

# Asks, then installs a mod from a GitHub repository (used by "+ Add from GitHub" and Find mods).
function Install-ModFromRepo($b, [string]$repoText, $owner = $win) {
    $repo = ConvertTo-RepoName $repoText
    $rel = Get-GitHubRelease $repo
    $pick = Select-ModAsset $rel
    if (-not $pick) { throw "The newest release of $repo ($($rel.tag_name)) has no .asi, .dll or .zip download, so it can't be installed here. (.7z/.rar, installers and launchers aren't supported: follow the mod's own instructions.)" }
    $sums = $rel.assets | Where-Object { $_.name -match '(?i)sha256|checksum|sums' } | Select-Object -First 1
    $hasSum = $sums -or ((Get-Prop $pick 'digest' '') -match '^sha256:')
    $name = ($repo -split '/')[1]
    if (Get-ModRecords $b | Where-Object name -eq $name) { throw "$name is already installed for $($b.name). Use Update in the Mods tab instead." }
    $needs = @()
    if (("$($rel.body)") -match '(?i)vicehook') { $needs += 'ViceHook' }
    if (("$($rel.body)") -match '(?i)\bVISE\b') { $needs += 'VISE' }
    $msg = "Install $name $($rel.tag_name) for $($b.name)?`n`nFrom: github.com/$repo`nFile: $($pick.name)`nChecksum: $(if ($hasSum) { 'yes, will be verified' } else { 'NONE (the download cannot be checked for tampering)' })$(if ($needs) { "`n`nIts release notes mention $($needs -join ' and '). If the mod needs it, install that first, by its own instructions." })`n`nIt is scanned with Microsoft Defender before anything is copied.`n`n$modWarning"
    if ([Windows.MessageBox]::Show($owner, $msg, 'Add mod', 'YesNo', $(if ($hasSum) { 'Question' } else { 'Warning' })) -ne 'Yes') { return $false }
    $extra = @('-Repo', $repo, '-Asset', "`"$($pick.name)`"")
    if (-not $hasSum) { $extra += '-AllowNoChecksum' }
    Start-ModWindow $b $extra
    $true
}

$ui.BtnModGit.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    Add-Type -AssemblyName Microsoft.VisualBasic
    $text = [Microsoft.VisualBasic.Interaction]::InputBox("GitHub repository of the mod (owner/name or its link):", 'Add mod from GitHub', '')
    if (-not $text.Trim()) { return }
    $null = Install-ModFromRepo $b $text
} })

$ui.BtnModFile.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = "Add a mod to $($b.name)"
    $dlg.Filter = 'Mods (*.asi;*.dll;*.zip)|*.asi;*.dll;*.zip'
    if (-not $dlg.ShowDialog($win)) { return }
    $name = [IO.Path]::GetFileNameWithoutExtension($dlg.FileName)
    if (Get-ModRecords $b | Where-Object name -eq $name) { throw "A mod named $name is already installed for $($b.name). Remove it first to replace it with this file." }
    $msg = "Add $(Split-Path -Leaf $dlg.FileName) to $($b.name)?`n`nIt is scanned with Microsoft Defender first, then copied into the mods folder. Its SHA-256 and a VirusTotal link are shown so you can double-check it.`n`n$modWarning"
    if ([Windows.MessageBox]::Show($win, $msg, 'Add mod', 'YesNo', 'Question') -ne 'Yes') { return }
    Start-ModWindow $b @('-File', "`"$($dlg.FileName)`"")
} })

$ui.BtnModToggle.Add_Click({ Invoke-Safe {
    $m = $ui.ModList.SelectedItem
    Set-ModEnabled $m.Build $m.Mod (-not $m.Mod.Enabled)
    $ui.Status.Text = "$($m.Name) turned $(if ($m.Mod.Enabled) { 'off' } else { 'on' }). It takes effect the next time the game starts."
    Update-ModList
} })

$ui.BtnModUpdate.Add_Click({ Invoke-Safe {
    $m = $ui.ModList.SelectedItem
    $msg = "Update $($m.Name) $($m.Version) -> $($m.Latest) for $($m.Build.name)?`n`nThe download is checked (checksum if the release has one, Microsoft Defender) and the old version is kept in backup-mods in the build's folder."
    if ([Windows.MessageBox]::Show($win, $msg, 'Update mod', 'YesNo', 'Question') -ne 'Yes') { return }
    Start-ModWindow $m.Build @('-ModName', "`"$($m.Name)`"")
} })

$ui.BtnModRemove.Add_Click({ Invoke-Safe {
    $m = $ui.ModList.SelectedItem
    $msg = "Remove $($m.Name) from $($m.Build.name)?`n`nIts $(@($m.Mod.Files).Count) file(s) go to the Recycle Bin, so you can restore them from there:`n" + ((@($m.Mod.Files) | Select-Object -First 8) -join "`n")
    if ([Windows.MessageBox]::Show($win, $msg, 'Remove mod', 'YesNo', 'Question') -ne 'Yes') { return }
    Remove-Mod $m.Build.name $m.Mod
    $ui.Status.Text = "$($m.Name) removed (in the Recycle Bin)."
    Update-ModList
} })

$ui.BtnModFolder.Add_Click({ Invoke-Safe {
    $p = (Get-ModRoots $ui.List.SelectedItem.Build).On
    New-Item -ItemType Directory -Force $p | Out-Null
    Start-Process explorer.exe $p
} })

$ui.BtnFolder.Add_Click({ Invoke-Safe { Start-Process explorer.exe $ui.List.SelectedItem.Build.folder } })
$makeReport = { Invoke-Safe {
    $b = $ui.List.SelectedItem.Build; if (-not $b) { return }
    if (Get-ExeProcess $b) { throw "$($b.name) is running. Make the report after it closes (or crashes), so the logs are complete." }
    $ui.Status.Text = "Making a crash report for $($b.name)..."; $win.Dispatcher.Invoke([action]{}, 'Background')
    $zip = New-CrashReport $b
    Start-Process explorer.exe -ArgumentList "/select,`"$zip`""
    $ui.Status.Text = "Crash report saved: $(Split-Path -Leaf $zip) (in the launcher's crash-reports folder). Your name, PC name and addresses are hidden; saves aren't included."
} }
$ui.BtnProblemReport.Add_Click($makeReport)
$ui.BtnReport.Add_Click($makeReport)
$ui.BtnLog.Add_Click({ Invoke-Safe { $b = $ui.List.SelectedItem.Build; Start-Process notepad.exe (Join-Path $b.folder (Get-Prop $b 'log' 'logs\play.log')) } })

$ui.BtnUpdate.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build; $s = $state[$b.name]
    if (-not $s.installed) {
        $msg = "Install $($b.name) from github.com/$($b.repo) into`n$($b.folder)?`n`nIt downloads the newest release, checks its checksum, scans it with Microsoft Defender, and fetches DLSS/FSR runtimes if the build has a script for them."
        if ([Windows.MessageBox]::Show($win, $msg, 'Install', 'YesNo', 'Question') -ne 'Yes') { return }
        Start-UpdateWindow $b @('-Install')
    } else {
        $msg = "Update $($b.name) $($s.installed) -> $($s.latest)?`n`nThe download is checked (checksum + Microsoft Defender) before anything changes, and your current program files, saves and settings are backed up to backup-$($s.installed) in its folder first."
        if ([Windows.MessageBox]::Show($win, $msg, 'Update', 'YesNo', 'Question') -ne 'Yes') { return }
        Start-UpdateWindow $b @()
    }
} })

$ui.BtnNv.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    $exe = Join-Path $b.folder $b.exe
    $msg = "Set the NVIDIA shader-heap driver setting for $($b.exe)?`n`nWithout it the game can crash with 'device removed' (0x887A0005). Windows will ask for administrator rights; it runs:`n$exe nvprofile"
    if ([Windows.MessageBox]::Show($win, $msg, 'NVIDIA fix', 'YesNo', 'Question') -ne 'Yes') { return }
    $p = Start-Process $exe -ArgumentList 'nvprofile' -Verb RunAs -WorkingDirectory $b.folder -WindowStyle Hidden -PassThru
    $procs[$b.name] = $p
    $ui.Status.Text = "Setting the NVIDIA shader heap for $($b.exe)..."
    Update-List
} })

$ui.BtnRemove.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    $msg = "Remove $($b.name) from the launcher's list?`n`nNo files are deleted: $($b.folder) stays as it is. You can delete it yourself later."
    if ([Windows.MessageBox]::Show($win, $msg, 'Remove from list', 'YesNo', 'Question') -ne 'Yes') { return }
    $cfg = Read-Config
    $cfg.builds = @($cfg.builds | Where-Object name -ne $b.name)
    Save-Config $cfg
    $state.Remove($b.name)
    Update-List
} })

$uninstallScript = Join-Path $PSScriptRoot 'lib\Uninstall-Build.ps1'
$ui.BtnUninstall.Add_Click({ Invoke-Safe {
    $b = $ui.List.SelectedItem.Build
    $win.Cursor = 'Wait'
    try {
        $ci = Get-Item -LiteralPath (Join-Path $b.folder 'cache') -Force -ErrorAction SilentlyContinue
        $shared = $ci -and ($ci.Attributes -band [IO.FileAttributes]::ReparsePoint)
        $cacheMB = if ($shared) { 0 } elseif (Test-Path (Join-Path $b.folder 'cache')) { [math]::Round(((Get-ChildItem (Join-Path $b.folder 'cache') -Recurse -File -Force | Measure-Object Length -Sum).Sum) / 1MB) } else { 0 }
        $allMB = $cacheMB + [math]::Round(((Get-ChildItem $b.folder -Directory -Force | Where-Object Name -ne 'cache' | Get-ChildItem -Recurse -File -Force | Measure-Object Length -Sum).Sum + (Get-ChildItem $b.folder -File -Force | Measure-Object Length -Sum).Sum) / 1MB)
        $sum = Get-SaveSummary (Join-Path $b.folder 'data')
    } finally { $win.Cursor = $null }
    $msg = "Uninstall $($b.name)?`n`n" +
        $(if ($sum.Files) { "1. Its saves ($(if ($sum.Mission) { "'$($sum.Mission)', $(Format-Progress $sum.Progress)" } else { "$($sum.Files) files" })) are copied into the save library first, so you can load them into another build.`n" } else { "1. It has no saves to keep.`n" }) +
        $(if ($shared) { "2. Its shader cache is shared with another build: only the link is removed, the cache stays.`n" } else { "2. Its shader cache ($cacheMB MB) is deleted for good (only a cache; too big for the Recycle Bin).`n" }) +
        "3. The rest of $($b.folder) ($($allMB - $cacheMB) MB: program, settings, mods, backups, logs) goes to the Recycle Bin.`n" +
        "4. Desktop shortcuts that start it go to the Recycle Bin.`n5. It is taken off this list.`n`nFrees about $allMB MB once the Recycle Bin is emptied."
    if ([Windows.MessageBox]::Show($win, $msg, 'Uninstall', 'YesNo', 'Warning') -ne 'Yes') { return }
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$uninstallScript`"", '-Name', "`"$($b.name)`"")
    $procs[$b.name] = Start-Process powershell -ArgumentList $a -PassThru
    $ui.Status.Text = "Uninstalling $($b.name) in its own window. The list refreshes when it finishes."
    Update-List
} })

# ---- Find mods (PortWatch catalogue) ----
# PortWatch (portwatch-vi.xyz) lists GTA VI mods with links to each creator's repository and testers'
# "worked on <build>" reports. The launcher only reads its public catalogue (data/mods.json); installs go
# through the usual GitHub checks (checksum, Defender, VirusTotal link).
[xml]$findXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="Find mods" Width="1080" Height="680" MinWidth="860" MinHeight="480"
        Background="#111814" Foreground="#E3E9E1" FontFamily="Segoe UI" FontSize="13" WindowStartupLocation="CenterOwner">
  <DockPanel Margin="16">
    <DockPanel DockPanel.Dock="Top" Margin="0,0,0,12">
      <TextBlock Name="FTitle" FontSize="20" FontWeight="SemiBold" VerticalAlignment="Center"/>
      <TextBlock Name="FSource" Foreground="#93A197" FontSize="11" VerticalAlignment="Center" HorizontalAlignment="Right"/>
    </DockPanel>
    <WrapPanel DockPanel.Dock="Top" Margin="0,0,0,10">
      <TextBox Name="FSearch" Width="260" Padding="6,4" Background="#101612" Foreground="#E3E9E1" BorderBrush="#243029" Margin="0,0,10,0" VerticalContentAlignment="Center"/>
      <ComboBox Name="FCat" Width="170" Margin="0,0,10,0"/>
      <ComboBox Name="FSort" Width="190" Margin="0,0,10,0"/>
      <CheckBox Name="FWorks" Foreground="#E3E9E1" VerticalAlignment="Center" IsChecked="True" Margin="0,0,12,0"/>
      <CheckBox Name="FOnlyGood" Content="Only reported working (3 in 4)" Foreground="#E3E9E1" VerticalAlignment="Center"/>
    </WrapPanel>
    <Border DockPanel.Dock="Bottom" Background="#141C17" CornerRadius="10" Padding="14,10" Margin="0,10,0,0">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
          <Button Name="FPage" Content="Open its page" Padding="12,6" Margin="0,0,8,0"/>
          <Button Name="FInstall" Content="Install" Padding="18,6" FontWeight="SemiBold" Background="#6E9F5E" Foreground="White" BorderBrush="#6E9F5E"/>
        </StackPanel>
        <StackPanel Margin="0,0,14,0">
          <TextBlock Name="FName" FontSize="15" FontWeight="SemiBold"/>
          <TextBlock Name="FDesc" Foreground="#C3CEC4" TextWrapping="Wrap" Margin="0,3,0,0"/>
          <TextBlock Name="FMeta" Foreground="#93A197" FontSize="11" TextWrapping="Wrap" Margin="0,4,0,0"/>
        </StackPanel>
      </DockPanel>
    </Border>
    <ListView Name="FList" Background="#101612" Foreground="#E3E9E1" BorderBrush="#243029">
      <ListView.View>
        <GridView>
          <GridViewColumn Header="Mod" Width="210" DisplayMemberBinding="{Binding Name}"/>
          <GridViewColumn Header="Category" Width="100" DisplayMemberBinding="{Binding Cat}"/>
          <GridViewColumn Header="Worked" Width="80" DisplayMemberBinding="{Binding Works}"/>
          <GridViewColumn Header="Stars" Width="60" DisplayMemberBinding="{Binding Stars}"/>
          <GridViewColumn Header="Release" Width="110" DisplayMemberBinding="{Binding Tag}"/>
          <GridViewColumn Header="Updated" Width="95" DisplayMemberBinding="{Binding Updated}"/>
          <GridViewColumn Header="Installed" Width="70" DisplayMemberBinding="{Binding Have}"/>
          <GridViewColumn Header="What it does" Width="330" DisplayMemberBinding="{Binding Short}"/>
        </GridView>
      </ListView.View>
    </ListView>
  </DockPanel>
</Window>
'@

$catNames = [ordered]@{ '' = 'All categories'; menus = 'Menus and trainers'; fun = 'Fun and gameplay'; graphics = 'Graphics'; fixes = 'Fixes'
    hooks = 'Frameworks and hooks'; other = 'Other'; multiplayer = 'Multiplayer'; }
$script:pwCache = $null

function Get-PortWatchMods {
    if (-not $script:pwCache -or ((Get-Date) - $script:pwCache.at).TotalMinutes -gt 30) {
        # Read the bytes as UTF-8 ourselves: the server sends no charset, and PowerShell would guess Latin-1.
        $resp = Invoke-WebRequest -Uri 'https://portwatch-vi.xyz/data/mods.json' -Headers @{ 'User-Agent' = 'game-launcher' } -UseBasicParsing -TimeoutSec 30
        $data = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray()) | ConvertFrom-Json
        $script:pwCache = @{ at = (Get-Date); mods = @($data.mods); updated = $data.updated }
    }
    $script:pwCache
}

function Show-FindMods($b) {
    $win.Cursor = 'Wait'
    try { $pw = Get-PortWatchMods } finally { $win.Cursor = $null }
    $d = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $findXaml))
    # Same list, header, button and text styles as the main window (dark rows, moss-green selection).
    foreach ($k in $win.Resources.Keys) { $d.Resources[$k] = $win.Resources[$k] }
    if ($win.IsVisible) { $d.Owner = $win }
    $f = @{}; foreach ($n in 'FTitle', 'FSource', 'FSearch', 'FCat', 'FSort', 'FWorks', 'FOnlyGood', 'FList', 'FName', 'FDesc', 'FMeta', 'FPage', 'FInstall') { $f[$n] = $d.FindName($n) }
    # PortWatch names ports after their repository (skuza-oss/vodka -> "vodka"), so copies like "VODKA Modded" match too.
    $repoName = ((Get-Prop $b 'repo' '') -split '/')[-1]
    $port = (Get-Prop $b 'portwatch' $(if ($repoName) { $repoName } else { $b.name })).ToLowerInvariant()
    $f.FTitle.Text = "Find mods for $($b.name)"
    $f.FSource.Text = "From PortWatch (portwatch-vi.xyz), $(@($pw.mods).Count) mods, updated $(Format-When $pw.updated). Mods are made by their creators, not checked by this launcher."
    $f.FWorks.Content = "Tested on $port"
    foreach ($k in $catNames.Keys) { [void]$f.FCat.Items.Add($catNames[$k]) }; $f.FCat.SelectedIndex = 0
    foreach ($o in 'Most reports of working', 'Most stars', 'Recently updated', 'Name') { [void]$f.FSort.Items.Add($o) }; $f.FSort.SelectedIndex = 0
    $installed = @(Get-ModRecords $b | ForEach-Object { "$($_.repo)".ToLowerInvariant() })
    $rows = foreach ($m in @($pw.mods | Where-Object { $_.category -ne 'launchers' })) {   # whole launchers aren't drop-in mods
        $gh = Get-Prop $m 'gh' $null
        $w = @((Get-Prop $m 'works' @()) | Where-Object { $_.build -eq $port }) | Select-Object -First 1
        $desc = if ($gh) { "$(Get-Prop $gh 'description' '')" } else { '' }
        $desc = ($desc -replace '\s*\|\s*portwatch-verify-\S+', '').Trim()
        $rel = if ($gh) { Get-Prop $gh 'release' $null } else { $null }
        $pushed = if ($gh -and (Get-Prop $gh 'pushedAt' '')) { [datetime]$gh.pushedAt } else { $null }
        [pscustomobject]@{
            Name = $m.name; Repo = $m.repo; Category = $m.category; Cat = $(if ($catNames.Contains("$($m.category)")) { $catNames["$($m.category)"] } else { $m.category })
            Yes = $(if ($w) { [int]$w.yes } else { 0 }); N = $(if ($w) { [int]$w.n } else { 0 })
            Works = $(if ($w) { "$($w.yes) of $($w.n)" } else { '' })
            Stars = $(if ($gh) { [int](Get-Prop $gh 'stars' 0) } else { 0 }); Tag = $(if ($rel) { $rel.tag } else { '(none)' })
            Pushed = $pushed; Updated = $(if ($pushed) { $pushed.ToString('yyyy-MM-dd') } else { '' })
            Licence = $(if ($gh) { Get-Prop $gh 'licence' 'none' } else { 'none' }); Archived = [bool]($gh -and (Get-Prop $gh 'archived' $false))
            Desc = $desc; Short = $(if ($desc.Length -gt 90) { $desc.Substring(0, 90) + '...' } else { $desc })
            Have = $(if ($installed -contains "$($m.repo)".ToLowerInvariant()) { 'yes' } else { '' })
            HasRelease = [bool]$rel
        }
    }
    $rows = @($rows)
    $apply = {
        $q = $f.FSearch.Text.Trim()
        $cat = @($catNames.Keys)[$f.FCat.SelectedIndex]
        $v = $rows | Where-Object {
            (-not $q -or "$($_.Name) $($_.Repo) $($_.Desc)" -match [regex]::Escape($q)) -and
            (-not $cat -or $_.Category -eq $cat) -and
            (-not $f.FWorks.IsChecked -or $_.N -gt 0) -and
            (-not $f.FOnlyGood.IsChecked -or ($_.N -ge 3 -and $_.Yes * 4 -ge $_.N * 3))
        }
        $v = switch ($f.FSort.SelectedIndex) {
            0 { $v | Sort-Object @{ e = { $_.N }; Descending = $true }, @{ e = { $_.Stars }; Descending = $true } }
            1 { $v | Sort-Object Stars -Descending }
            2 { $v | Sort-Object Pushed -Descending }
            default { $v | Sort-Object Name }
        }
        $f.FList.ItemsSource = @($v)
        & $showSel
    }
    $showSel = {
        $r = $f.FList.SelectedItem
        $f.FInstall.IsEnabled = [bool]($r -and $r.HasRelease -and -not $r.Have -and -not $r.Archived)
        $f.FPage.IsEnabled = [bool]$r
        if (-not $r) { $f.FName.Text = "$(@($f.FList.ItemsSource).Count) mod(s) shown"; $f.FDesc.Text = 'Pick one to see what it does.'; $f.FMeta.Text = ''; return }
        $f.FName.Text = $r.Name
        $f.FDesc.Text = $(if ($r.Desc) { $r.Desc } else { '(no description)' })
        $f.FMeta.Text = "github.com/$($r.Repo)  ·  $($r.Cat)  ·  licence: $($r.Licence)  ·  latest release: $($r.Tag)  ·  " +
            $(if ($r.N) { "testers: worked $($r.Yes) of $($r.N) times on $port" } else { "no test reports for $port yet" }) +
            $(if ($r.Archived) { '  ·  ARCHIVED by its creator' }) + $(if ($r.Have) { '  ·  already installed' }) +
            $(if (-not $r.HasRelease) { '  ·  no release to install (see its page)' })
    }
    $f.FSearch.Add_TextChanged($apply); $f.FCat.Add_SelectionChanged($apply); $f.FSort.Add_SelectionChanged($apply)
    $f.FWorks.Add_Click($apply); $f.FOnlyGood.Add_Click($apply)
    $f.FList.Add_SelectionChanged($showSel)
    $f.FPage.Add_Click({ $r = $f.FList.SelectedItem; if ($r) { Start-Process "https://github.com/$($r.Repo)" } })
    $f.FInstall.Add_Click({
        $r = $f.FList.SelectedItem
        try { if (Install-ModFromRepo $b $r.Repo $d) { $d.Close() } }
        catch { [Windows.MessageBox]::Show($d, $_.Exception.Message, 'Install mod', 'OK', 'Warning') | Out-Null }
    })
    & $apply
    if ($script:FindSnap) {   # -Snapshot x.png -Tab 9: render this window with a row selected
        $f.FList.SelectedIndex = 1
        $d.Left = -20000; $d.ShowActivated = $false; $d.Show(); $d.Dispatcher.Invoke([action]{}, 'ApplicationIdle')
        $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$d.ActualWidth), ([int]$d.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($d.Content); $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [IO.File]::Create($script:FindSnap); $enc.Save($fs); $fs.Close(); $d.Close(); return
    }
    if ($script:FindSelfTest) {
        "find mods: $(@($rows).Count) in catalogue, $(@($f.FList.ItemsSource).Count) tested on $port; top 5:"
        @($f.FList.ItemsSource) | Select-Object -First 5 | ForEach-Object { "    $($_.Name) | $($_.Works) | *$($_.Stars) | $($_.Tag)" }
        $f.FSearch.Text = 'CopBlips'
        "search 'CopBlips': " + ((@($f.FList.ItemsSource) | ForEach-Object { "$($_.Name) ($($_.Repo), $($_.Works))" }) -join '; ')
        $f.FList.SelectedIndex = 0
        "  details: $($f.FMeta.Text) | install enabled=$($f.FInstall.IsEnabled)"
        $f.FSearch.Text = ''; $f.FOnlyGood.IsChecked = $true; & $apply
        "only reported working: $(@($f.FList.ItemsSource).Count)"
        return
    }
    [void]$d.ShowDialog()
}
$ui.BtnModFind.Add_Click({ Invoke-Safe { Show-FindMods $ui.List.SelectedItem.Build } })

# Videos tab events
# Window buttons in the tab bar (Windows' own title bar is replaced by it)
$ui.CapMin.Add_Click({ $win.WindowState = 'Minimized' })
$ui.CapMax.Add_Click({ $win.WindowState = $(if ($win.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) })
$ui.CapClose.Add_Click({ $win.Close() })
$win.Add_StateChanged({
    $max = $win.WindowState -eq 'Maximized'
    $ui.CapMax.Content = [string][char]$(if ($max) { 0xE923 } else { 0xE922 }); $ui.CapMax.ToolTip = $(if ($max) { 'Restore' } else { 'Maximize' })
    # A maximized borderless window hangs over the screen edge by the resize border; pad it back in.
    $pad = if ($max -and $win.WindowStyle -ne 'None') { $t = [Windows.SystemParameters]::WindowResizeBorderThickness; $t.Left + 2 } else { 0 }
    $ui.AppRoot.Margin = $pad
    if (Get-Command Update-TabCutout -ErrorAction SilentlyContinue) { $win.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Loaded, [action]{ Update-TabCutout }) | Out-Null }
})

# The Qwen4 tab (local AI chat) and the tab bar
. (Join-Path $PSScriptRoot 'lib\Ai.ps1')

# Home page events
$ui.HomeNav.Add_Click({ Invoke-Safe { Show-Home } })
$ui.HomeNav.Add_MouseEnter({ if ($script:view -ne 'home') { $ui.HomeBd.Background = '#161F1A' } })
$ui.HomeNav.Add_MouseLeave({ if ($script:view -ne 'home') { $ui.HomeBd.Background = 'Transparent' } })
$ui.ArcadeNav.Add_Click({ Invoke-Safe { Show-Arcade } })
$ui.ArcadeNav.Add_MouseEnter({ if ($script:view -ne 'arcade') { $ui.ArcadeBd.Background = '#161F1A' } })
$ui.ArcadeNav.Add_MouseLeave({ if ($script:view -ne 'arcade') { $ui.ArcadeBd.Background = 'Transparent' } })
$ui.GameMines.Add_Click({ Invoke-Safe { Open-Game 'minesweeper' } })
$ui.GameSnake.Add_Click({ Invoke-Safe { Open-Game 'snake' } })
$ui.GamePong.Add_Click({ Invoke-Safe { Open-Game 'pong' } })
$ui.BtnRaceRefresh.Add_Click({ Invoke-Safe { Start-RaceCheck -Force } })
$ui.BtnRaceSite.Add_Click({ Invoke-Safe { Start-Process 'https://portwatch-vi.xyz/#race' } })
$ui.RaceList.Add_SelectionChanged({ if ($ui.RaceList.SelectedItem) { $ui.RaceList.SelectedItem = $null } })
# Right-click a leaderboard row: copy (or open) its code link.
$script:raceMenuRow = $null
$raceMenu = New-Object Windows.Controls.ContextMenu
$raceCopy = New-Object Windows.Controls.MenuItem; $raceOpen = New-Object Windows.Controls.MenuItem -Property @{ Header = 'Open in browser' }
[void]$raceMenu.Items.Add($raceCopy); [void]$raceMenu.Items.Add($raceOpen)
$ui.RaceList.ContextMenu = $raceMenu
$ui.RaceList.Add_PreviewMouseRightButtonDown({ param($s, $e)
    # The row under the mouse: up from what was clicked (a link's text is not a Visual, so its logical parent first).
    $d = $e.OriginalSource
    while ($d -and -not ($d -is [Windows.Controls.ListBoxItem])) {
        $d = if ($d -is [Windows.Media.Visual]) { [Windows.Media.VisualTreeHelper]::GetParent($d) } else { [Windows.LogicalTreeHelper]::GetParent($d) }
    }
    $script:raceMenuRow = if ($d) { $d.DataContext } else { $null }
})
$ui.RaceList.Add_ContextMenuOpening({ param($s, $e)
    $r = $script:raceMenuRow
    if (-not $r -or -not $r.Url) { $e.Handled = $true; return }     # no row, or PortWatch has no code link for it: no menu
    $raceCopy.Header = if ($r.Url -match '^https://github\.com/') { 'Copy GitHub link' } else { 'Copy code link' }
})
$raceCopy.Add_Click({ Invoke-Safe { $r = $script:raceMenuRow; if ($r -and $r.Url) { [Windows.Clipboard]::SetText($r.Url); $ui.Status.Text = "Copied $($r.Url)" } } })
$raceOpen.Add_Click({ Invoke-Safe { $r = $script:raceMenuRow; if ($r -and $r.Url -and $script:raceUrls -and $script:raceUrls.Contains($r.Url)) { Start-Process $r.Url } } })
# The leaderboard's GitHub links open in your browser (only github.com links are followed).
$ui.RaceList.AddHandler([Windows.Documents.Hyperlink]::RequestNavigateEvent, [Windows.Navigation.RequestNavigateEventHandler]{ param($s, $e)
    $e.Handled = $true
    $u = "$($e.Uri)"
    if ($u -and $script:raceUrls -and $script:raceUrls.Contains($u)) { Invoke-Safe { Start-Process $u } }   # only the links the board made
})
$ui.BtnFriendsRefresh.Add_Click({ Invoke-Safe { Start-FriendsGet } })
$shareChanged = { Invoke-Safe {
    $on = [bool]$ui.FriendsShare.IsChecked
    if ($on -eq ((Get-Prop $script:lstate 'shareActivity' 'on') -ne 'off')) { return }   # set from code, not a click
    if ($on) { $script:lstate.shareActivity = 'on'; Save-LState; $script:actNext = [datetime]::MinValue }
    else { if ((Get-PlayerName) -ne 'Player') { Hide-Activity (Get-PlayerName) }; $script:lstate.shareActivity = 'off'; Save-LState }
    Update-Friends
} }
$ui.FriendsShare.Add_Checked($shareChanged); $ui.FriendsShare.Add_Unchecked($shareChanged)
$ui.HomeTabRace.Add_Click({ Set-HomeTab 'race' })
$ui.HomeTabVideos.Add_Click({ Set-HomeTab 'videos' })
$ui.ScoreEasy.Add_Click({ Set-ScoreVariant 0 })
$ui.ScoreOnline.Add_Click({ Set-ScoreScope 'online' })
$ui.ScoreLocal.Add_Click({ Set-ScoreScope 'local' })
$ui.ScoreMedium.Add_Click({ Set-ScoreVariant 1 })
$ui.ScoreHard.Add_Click({ Set-ScoreVariant 2 })
$ui.PlayerName.Add_LostFocus({ Save-PlayerName })
$ui.PlayerName.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { Save-PlayerName; Focus-Game } })
$ui.VodPoster.Add_MouseLeftButtonUp({ Invoke-Safe { Start-Video } })
$ui.VidList.Add_SelectionChanged({ $r = $ui.VidList.SelectedItem; if ($r) { Invoke-Safe { Select-Video $r.Video } } })
$ui.PlayerArea.Add_SizeChanged({ Update-PlayerSize })
$ui.BtnVidRefresh.Add_Click({ Invoke-Safe { Start-VideoCheck -Force } })
$ui.BtnVodYouTube.Add_Click({ Invoke-Safe { Pause-Video; if ($script:vodId) { Start-Process "https://www.youtube.com/watch?v=$($script:vodId)" } } })
$ui.BtnResume.Add_Click({ Invoke-Safe {
    $b = $script:resumeBuild; if (-not $b) { return }
    $spec = if ($script:lstate.console[$b.name] -eq 'X' -and (Get-Prop $b 'playSeriesX' '')) { Get-Prop $b 'playSeriesX' } else { Get-Prop $b 'play' }
    Start-PlayFile $b $spec; Update-Resume
} })
$win.Add_KeyDown({ param($s2, $e2) if ($e2.Key -eq 'Escape' -and $script:fsSaved) { Set-PlayerFullScreen $false } })
# Settings tab events
$ui.SetSearch.Add_TextChanged({
    $win.FindName('SetSearchHint').Visibility = $(if ($ui.SetSearch.Text) { 'Collapsed' } else { 'Visible' })
    Set-SettingsFilter
})
$ui.SetMain.Add_Checked({ Set-SettingsFilter }); $ui.SetAdv.Add_Checked({ Set-SettingsFilter })
$ui.SetChanged.Add_Click({ Set-SettingsFilter })
# A dropdown in the list changed a value: finish the row's edit so "not saved yet" and the counts update.
$ui.SetList.AddHandler([Windows.Controls.Primitives.Selector]::SelectionChangedEvent, [Windows.Controls.SelectionChangedEventHandler]{
    param($sender, $e)
    if ($e.OriginalSource -is [Windows.Controls.ComboBox] -and $e.OriginalSource.DataContext -is [Data.DataRowView]) {
        $e.OriginalSource.DataContext.EndEdit()
        Update-SettingsInfo
    }
})
$ui.BtnSetUndo.Add_Click({ Invoke-Safe {
    foreach ($r in $script:set.table.Rows) { if ($r.Value -ne $r.Saved) { $r.Value = $r.Saved } }
    $script:set.table.AcceptChanges(); Update-SettingsInfo
} })
$ui.BtnSetFile.Add_Click({ Invoke-Safe { Start-Process notepad.exe $script:set.path } })
$ui.BtnSetSave.Add_Click({ Invoke-Safe {
    $b = $script:set.build
    if (Get-ExeProcess $b) { throw "$($b.name) is running. Close the game first, or change settings in game with F10." }
    $ch = Get-SetChanges
    if (-not $ch.Count) { return }
    $restart = @($script:set.table.Rows | Where-Object { $ch.ContainsKey($_.Key) -and $_.When } | ForEach-Object { $_.Name })
    Save-GameSettings $script:set.path $ch
    $script:set.build = $null                      # reload from the file just written
    Update-SettingsTab $b $false
    $ui.Status.Text = "Saved $($ch.Count) setting(s) for $($b.name)." + $(if ($restart) { " Applies when the game next starts: $($restart -join ', ')." })
} })

# ---- Add build dialog ----
[xml]$addXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="Add build from GitHub" Width="560" SizeToContent="Height" ResizeMode="NoResize"
        Background="#121915" Foreground="#E3E9E1" FontFamily="Segoe UI" FontSize="13" WindowStartupLocation="CenterOwner">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Background" Value="#2E3B33"/><Setter Property="Foreground" Value="#E3E9E1"/>
      <Setter Property="BorderBrush" Value="#3B4A40"/><Setter Property="Padding" Value="14,6"/><Setter Property="Margin" Value="8,0,0,0"/>
      <Style.Triggers><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger></Style.Triggers>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#1D2722"/><Setter Property="Foreground" Value="#E3E9E1"/><Setter Property="BorderBrush" Value="#3B4A40"/>
      <Setter Property="Padding" Value="4,3"/><Setter Property="Margin" Value="0,2,0,10"/>
    </Style>
    <Style TargetType="ComboBox"><Setter Property="Margin" Value="0,2,0,10"/></Style>
  </Window.Resources>
  <StackPanel Margin="16">
    <TextBlock Text="GitHub repository (owner/name or its link)"/>
    <DockPanel>
      <Button Name="Fetch" Content="Look up" DockPanel.Dock="Right" Margin="8,2,0,10"/>
      <TextBox Name="Repo"/>
    </DockPanel>
    <TextBlock Name="Found" Foreground="#93A197" TextWrapping="Wrap" Margin="0,0,0,10"/>
    <TextBlock Text="Download"/>
    <ComboBox Name="Asset"/>
    <TextBlock Text="Name in the launcher"/>
    <TextBox Name="BName"/>
    <TextBlock Text="Install folder (must be new or empty)"/>
    <TextBox Name="Folder"/>
    <TextBlock Text="Copy saves from"/>
    <ComboBox Name="Saves"/>
    <Border Name="AlBox" Visibility="Collapsed" Background="#1A231E" BorderBrush="#35513E" BorderThickness="1" CornerRadius="6" Padding="10,8" Margin="0,0,0,10">
      <StackPanel>
        <CheckBox Name="AlShare" Foreground="#E3E9E1" FontWeight="SemiBold" Content="Use my AmericasLauncher VODKA saves, settings and shader cache"/>
        <TextBlock Name="AlInfo" Foreground="#93A197" FontSize="12" TextWrapping="Wrap" Margin="20,4,0,0"/>
      </StackPanel>
    </Border>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,6,0,0">
      <Button Name="Ok" Content="Install" IsEnabled="False"/>
      <Button Name="Cancel" Content="Cancel"/>
    </StackPanel>
  </StackPanel>
</Window>
'@

function Show-AddDialog {
    $d = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $addXaml))
    $d.Owner = $win
    $c = @{}; foreach ($n in 'Fetch', 'Repo', 'Found', 'Asset', 'BName', 'Folder', 'Saves', 'Ok', 'Cancel', 'AlBox', 'AlShare', 'AlInfo') { $c[$n] = $d.FindName($n) }
    $c.Saves.Items.Add('(none)') | Out-Null
    foreach ($b in $script:cfg.builds) { $c.Saves.Items.Add($b.name) | Out-Null }
    $c.Saves.SelectedIndex = 0
    $ctx = @{ release = $null; repo = $null; sums = $null; al = $null }
    # AmericasLauncher's VODKA data on this PC (and not already shared with a build here): offered for VODKA builds.
    $al = Find-AmericasVodka
    if ($al -and -not ($script:cfg.builds | Where-Object { $l = Get-Item -LiteralPath (Join-Path $_.folder 'data') -Force -ErrorAction SilentlyContinue; $l -and ($l.Attributes -band [IO.FileAttributes]::ReparsePoint) -and @($l.Target)[0].TrimEnd('\') -ieq $al.Data })) {
        $ctx.al = $al; $s = $al.Summary
        $c.AlInfo.Text = "Found in $($al.Root): " + $(if ($s.Files) { "$(if ($s.Mission) { "'$($s.Mission)', $(Format-Progress $s.Progress) of the story, " })last saved $(Format-When $s.LastPlayed)" } else { 'settings, no saves yet' }) +
            $(if ($al.CacheGB) { ", $($al.CacheGB) GB shader cache" }) + ".`nThis build then plays on the same progress as AmericasLauncher's VODKA: nothing is copied or moved, and AmericasLauncher keeps working. Mods are not shared: add them in this build's Mods tab."
        $c.AlShare.Add_Click({ $c.Saves.IsEnabled = -not $c.AlShare.IsChecked; if ($c.AlShare.IsChecked) { $c.Saves.SelectedIndex = 0 } })
    }

    $c.Fetch.Add_Click({
        try {
            $ctx.repo = ConvertTo-RepoName $c.Repo.Text
            $c.Found.Text = 'Looking up...'
            $d.Dispatcher.Invoke([action]{}, 'Background')
            $rel = Get-GitHubRelease $ctx.repo
            $ctx.release = $rel
            $zips = @($rel.assets | Where-Object { $_.name -match '(?i)\.zip$' })
            $c.Asset.Items.Clear()
            foreach ($z in $zips) { $c.Asset.Items.Add($z.name) | Out-Null }
            $pref = $zips | Where-Object { $_.name -match '(?i)win' } | Select-Object -First 1
            $c.Asset.SelectedItem = if ($pref) { $pref.name } elseif ($zips) { $zips[0].name } else { $null }
            $ctx.sums = $rel.assets | Where-Object { $_.name -match '(?i)sha256|checksum|sums' } | Select-Object -First 1
            $short = ($ctx.repo -split '/')[1]
            if (-not $c.BName.Text) { $c.BName.Text = (Get-Culture).TextInfo.ToTitleCase($short) }
            # Next to the launcher's own folder (D:\Games\Dres Launcher -> D:\Games\Vodka), so it works on any drive.
            if (-not $c.Folder.Text) { $c.Folder.Text = [IO.Path]::Combine([IO.Path]::GetDirectoryName($script:LauncherRoot), ($c.BName.Text -replace '[\\/:*?"<>|]', '')) }
            if ($ctx.al) {   # VODKA and its forks use AmericasLauncher's data layout
                $isVodka = $ctx.repo -match '(?i)vodka'
                $c.AlBox.Visibility = if ($isVodka) { 'Visible' } else { 'Collapsed' }
                $c.AlShare.IsChecked = $isVodka; $c.Saves.IsEnabled = -not $isVodka
            }
            $sumsText = if ($ctx.sums) { "checksum file: $($ctx.sums.name)" } else { 'NO checksum file (you will be asked to confirm)' }
            $c.Found.Text = "Newest release: $($rel.tag_name) ($(([datetime]$rel.published_at).ToString('yyyy-MM-dd'))), $sumsText." +
                $(if (-not $zips) { "`nThis release has no .zip download, so it can't be installed here (installers like Setup.exe are not used)." } else { '' })
            $c.Ok.IsEnabled = [bool]$zips
        } catch { $c.Found.Text = "Not found: $($_.Exception.Message)"; $c.Ok.IsEnabled = $false }
    })
    $c.Cancel.Add_Click({ $d.Close() })
    $c.Ok.Add_Click({
        try {
            $name = $c.BName.Text.Trim(); $folder = $c.Folder.Text.Trim().TrimEnd('\')
            if (-not $name) { throw 'Give the build a name.' }
            $cfg = Read-Config
            if ($cfg.builds | Where-Object name -eq $name) { throw "There is already a build named $name." }
            if ($folder -notmatch '^[A-Za-z]:\\.+') { throw 'Give a full folder path, like D:\Games\MyBuild.' }
            if ($cfg.builds | Where-Object { $_.folder.TrimEnd('\') -ieq $folder }) { throw "$folder already belongs to another build." }
            if ((Test-Path $folder) -and (Get-ChildItem $folder -Force | Select-Object -First 1)) { throw "$folder is not empty. Pick a new folder." }
            $extra = @('-Install')
            if (-not $ctx.sums) {
                $m = "This release has no checksum file, so the download can't be checked for corruption or tampering. It will still be scanned with Microsoft Defender.`n`nInstall anyway?"
                if ([Windows.MessageBox]::Show($d, $m, 'No checksum', 'YesNo', 'Warning') -ne 'Yes') { return }
                $extra += '-AllowNoChecksum'
            }
            if ($ctx.al -and $c.AlBox.Visibility -eq 'Visible' -and $c.AlShare.IsChecked) {
                if (Get-Process vodka -ErrorAction SilentlyContinue) { throw 'VODKA is running. Close the game first, so its saves are not half-written while they are linked.' }
                $extra += @('-LinkDataFrom', "`"$($ctx.al.Root)`"")
            }
            elseif ($c.Saves.SelectedIndex -gt 0) { $extra += @('-CopySavesFrom', "`"$($c.Saves.SelectedItem)`"") }
            $entry = [pscustomobject]@{ name = $name; repo = $ctx.repo; folder = $folder; asset = "$($c.Asset.SelectedItem)"
                sums = $(if ($ctx.sums) { $ctx.sums.name } else { '' }); exe = ''; play = ''; playSeriesX = ''; log = 'logs\play.log'; readOnly = $false }
            $cfg.builds = @($cfg.builds) + $entry
            Save-Config $cfg
            $d.Close()
            $script:cfg = Read-Config
            Start-UpdateWindow $entry $extra
        } catch { [Windows.MessageBox]::Show($d, $_.Exception.Message, 'Add build', 'OK', 'Warning') | Out-Null }
    })
    [void]$d.ShowDialog()
}
$ui.BtnAdd.Add_Click({ Invoke-Safe { Show-AddDialog } })

# ---- The launcher's own updates (lib\Update-Launcher.ps1): checked in the background at start and every 6 hours ----
$script:selfJob = $null; $script:selfNext = [datetime]::MinValue; $script:selfRelease = $null
function Start-LauncherCheck {
    if ($script:selfJob -or (Get-Date) -lt $script:selfNext -or (Test-LauncherSource)) { return }
    $repo = Get-LauncherRepo; if (-not $repo) { return }
    $script:selfNext = (Get-Date).AddHours(6)
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($common, $repo) . $common; try { $r = Get-GitHubRelease $repo; [pscustomobject]@{ tag = $r.tag_name; body = [string]$r.body; url = $r.html_url } } catch { } }).AddArgument((Join-Path $PSScriptRoot 'lib\Common.ps1')).AddArgument($repo)
    $script:selfJob = @{ ps = $ps; handle = $ps.BeginInvoke() }
}
function Complete-LauncherCheck {
    if (-not $script:selfJob -or -not $script:selfJob.handle.IsCompleted) { return }
    try { $r = @($script:selfJob.ps.EndInvoke($script:selfJob.handle)) | Select-Object -Last 1 } catch { $r = $null }
    $script:selfJob.ps.Dispose(); $script:selfJob = $null
    if ($r -and $r.tag -and (Test-NewerVersion $r.tag (Get-LauncherVersion))) {
        $script:selfRelease = $r
        $ui.BtnLauncherUpdate.Content = "Update launcher to $($r.tag)"
        $ui.BtnLauncherUpdate.ToolTip = "You have v$(Get-LauncherVersion). Click to see what's new."
        $ui.BtnLauncherUpdate.Visibility = 'Visible'
    }
}
$ui.BtnLauncherUpdate.Add_Click({ Invoke-Safe {
    $r = $script:selfRelease; if (-not $r) { return }
    if ($script:cfg.builds | Where-Object { Get-ExeProcess $_ }) { throw 'A game is running. Close it before updating the launcher.' }
    $notes = ($r.body -replace "`r", '').Trim(); if ($notes.Length -gt 900) { $notes = $notes.Substring(0, 900) + '...' }
    $msg = "Update Dre's Launcher from v$(Get-LauncherVersion) to $($r.tag)?$(if ($notes) { "`n`nWhat's new:`n$notes" })`n`nThe launcher closes, the update is checked (checksum and Defender) and installed, and the launcher opens again. Your builds, saves, scores and settings are not touched; the old launcher files are kept in backups\."
    if ([Windows.MessageBox]::Show($win, $msg, 'Update launcher', 'YesNo', 'Question') -ne 'Yes') { return }
    Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $PSScriptRoot 'lib\Update-Launcher.ps1')`"", '-Tag', $r.tag, '-WaitPid', $PID, '-Restart')
    $win.Close()
} })

# Refresh: finished background checks, running games, and update windows that closed.
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(2)
$script:lastRunning = ''
$timer.Add_Tick({
    try {
        Complete-Check
        Complete-VideoCheck
        Update-AiState
        Update-ServerButton; Update-JoinButtons
        Complete-RaceCheck
        Complete-ScoreJobs
        Complete-LauncherCheck; Start-LauncherCheck
        if ($script:view -eq 'arcade' -and (Get-Date) -gt $script:scoreNext) { $script:scoreNext = (Get-Date).AddSeconds(60); Send-PendingScores; Update-ScoreBoard }
        if ($script:view -eq 'home') { Start-RaceCheck }      # every 10 minutes while Home is open
        if ((Get-Date) -gt $script:vidNext) { Start-VideoCheck }
        if ($script:view -eq 'home') { Update-Clock; if ((Get-Date).Second -lt 2) { Update-Resume } }
        $done = @($procs.Keys | Where-Object { $procs[$_].HasExited })
        foreach ($k in $done) { $procs.Remove($k) }
        $running = ($script:cfg.builds | Where-Object { Get-ExeProcess $_ } | ForEach-Object name) -join ','
        if ($done) { $script:lastRunning = $running; Update-List; Start-Check }
        elseif ($running -ne $script:lastRunning) { $script:lastRunning = $running; Update-List }
        Update-Activity (($running -split ',')[0])
        if ($script:view -eq 'home' -and (Get-Date) -gt $script:friendsNext) { Start-FriendsGet }
    } catch { }
})

$script:cfg = Read-Config
Update-List
Update-ServerButton; Update-JoinButtons
Update-Friends
Update-VideoTab
Set-HomeTab $(if ($script:lstate.homeTab) { $script:lstate.homeTab } else { 'race' })
$ui.PlayerName.Text = Get-PlayerName
if (-not $Select) { Show-Home }        # the launcher opens on Home
Show-AppTab $(if ($Tab -eq 8) { 'llm' } else { 'launcher' })

# First start on a new PC: builds.json has no game, or the game is not where it says. Ask where the dump's
# game_scarlett_master.exe is; the builds' play files start it from there.
function Find-GameExe {
    $g = [string](Get-Prop $script:cfg 'game' '')
    if ($g -and (Test-Path -LiteralPath $g)) { return }
    $msg = if ($g) { "The game isn't at $g any more." } else { 'Welcome! First, the launcher needs to know where your game is.' }
    [Windows.MessageBox]::Show($win, "$msg`n`nPick game_scarlett_master.exe in your game dump's folder next.", "Dre's Launcher", 'OK', 'Information') | Out-Null
    $d = New-Object Microsoft.Win32.OpenFileDialog
    $d.Title = 'Where is game_scarlett_master.exe?'; $d.Filter = 'The game (game_scarlett_master.exe)|game_scarlett_master.exe|Programs (*.exe)|*.exe'
    if ($d.ShowDialog($win)) {
        $script:cfg | Add-Member -NotePropertyName game -NotePropertyValue $d.FileName -Force
        Save-Config $script:cfg
        $ui.Status.Text = "Game set to $($d.FileName). Add a build with ""Add build from GitHub""."
    } else { $ui.Status.Text = 'No game picked yet. The launcher asks again next time (or set "game" in builds.json).' }
}
if (-not $SelfTest -and -not $Snapshot -and -not $env:LAUNCHER_TEST_ARCADE -and -not $env:LAUNCHER_TEST_PLAYER) { $win.Add_ContentRendered({ Invoke-Safe { Find-GameExe } }) }
if ($Snapshot) {
    Start-Check; Start-VideoCheck
    while (($script:check -and -not $script:check.handle.IsCompleted) -or ($script:videoJob -and -not $script:videoJob.handle.IsCompleted)) { Start-Sleep -Milliseconds 200 }
    Complete-Check; Complete-VideoCheck
    Start-FriendsGet; for ($i = 0; $i -lt 100 -and @($script:scoreJobs | Where-Object { $_.kind -eq 'friends' }).Count; $i++) { Start-Sleep -Milliseconds 150; Complete-ScoreJobs }
    if ($Select) { $ui.List.SelectedItem = $ui.List.ItemsSource | Where-Object Name -eq $Select | Select-Object -First 1 }
    if ($Tab -eq 9) { $script:FindSnap = $Snapshot; Show-FindMods $ui.List.SelectedItem.Build; return }
    if ($Tab -eq 10) { $script:noGameView = $true; Show-Arcade; while ($script:raceJob -and -not $script:raceJob.handle.IsCompleted) { Start-Sleep -Milliseconds 200 }; Complete-RaceCheck }
    if ($Tab -lt 7) { $ui.Tabs.SelectedIndex = $Tab }
    $win.Left = -20000; $win.ShowActivated = $false; $win.Show()
    $win.Dispatcher.Invoke([action]{}, 'ApplicationIdle')
    Update-TabCutout
    if ($env:LAUNCHER_SNAP_CHAT) { Send-Chat $env:LAUNCHER_SNAP_CHAT @(); for ($i = 0; $i -lt 600 -and ($script:ai.stream -or $script:ai.queued -or $script:ai.waitBox); $i++) { Start-Sleep -Milliseconds 100; Update-AiState; $win.Dispatcher.Invoke([action]{}, 'Background') } }
    if ($Tab -eq 7) {   # the floating window
        Show-ChatWindow; $f = $script:ai.float; $f.Left = -20000
        for ($i = 0; $i -lt 10; $i++) { Start-Sleep -Milliseconds 100; $f.Dispatcher.Invoke([action]{}, 'Background') }
        $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$f.ActualWidth), ([int]$f.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($f.Content)
        $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [IO.File]::Create($Snapshot); $enc.Save($fs); $fs.Close(); $script:ai.startedHere = $false; $f.Close(); $win.Close(); return
    }
    for ($i = 0; $i -lt 20; $i++) { Start-Sleep -Milliseconds 150; $win.Dispatcher.Invoke([action]{}, 'Background') }   # let web images arrive
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$win.ActualWidth), ([int]$win.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($win.Content)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [IO.File]::Create($Snapshot); $enc.Save($fs); $fs.Close(); $win.Close()
    return
}
if ($SelfTest) {
    Start-Check
    while ($script:check -and -not $script:check.handle.IsCompleted) { Start-Sleep -Milliseconds 200 }
    Complete-Check
    $ui.List.ItemsSource | ForEach-Object { "{0}: {1} [{2}] {3}" -f $_.Name, $_.Short, $_.Badge, $_.Extra }
    foreach ($r in $ui.List.ItemsSource) {
        $ui.List.SelectedItem = $r
        "  [{0}] pill='{1}' play={2} conX={3} update='{4}' visible={5} nv={6} | playtime={7} ({8}) | save='{9}' {10} {11} | problem={12}" -f $r.Name, $ui.PillText.Text, $ui.BtnPlay.IsEnabled, $ui.ConX.IsEnabled, $ui.BtnUpdate.Content, $ui.BtnUpdate.Visibility, $ui.BtnNv.Visibility, $ui.PlayTotal.Text, $ui.PlayInfo.Text, $ui.SaveMission.Text, $ui.SavePct.Text, $ui.SaveWhen.Text, $(if ($ui.ProblemCard.Visibility -eq 'Visible') { $ui.ProblemTitle.Text } else { 'none' })
    }
    $null = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $addXaml)); 'add dialog: loads'
    $script:FindSelfTest = $true
    $vb = $script:cfg.builds | Where-Object name -eq 'VODKA' | Select-Object -First 1
    if ($vb) {
        Show-FindMods $vb
    }
    foreach ($r in $ui.List.ItemsSource) {
        $ui.List.SelectedItem = $r
        "  [{0}] savesTab={1} {2} sets: {3}" -f $r.Name, $ui.SavesTab.IsEnabled, $ui.SaveCurrent.Text, ((@($ui.SaveList.ItemsSource) | ForEach-Object { "$($_.Name) ($($_.Type), played $($_.Played), $($_.Slots) slots)" }) -join '; ')
        "  [{0}] modsTab={1} more={2} mods: {3}" -f $r.Name, $ui.ModsTab.IsEnabled, $ui.BtnMore.IsEnabled, ((@($ui.ModList.ItemsSource) | ForEach-Object { "$($_.Name) $($_.OnText) $($_.Version) [$($_.Status)]" }) -join '; ')
        $t = $script:set.table
        if ($t) {
            "  [{0}] settingsTab={1} total={2} main shown={3} save={4}" -f $r.Name, $ui.SettingsTab.IsEnabled, $t.Rows.Count, @($t.DefaultView).Count, $ui.BtnSetSave.IsEnabled
            $ui.SetAdv.IsChecked = $true; $adv = @($t.DefaultView).Count
            $ui.SetChanged.IsChecked = $true; Set-SettingsFilter; $advChanged = @($t.DefaultView).Count
            $ui.SetChanged.IsChecked = $false; $ui.SetSearch.Text = 'frame'; $found = (@($t.DefaultView) | ForEach-Object { $_.Name }) -join ', '
            $ui.SetSearch.Text = ''; $ui.SetMain.IsChecked = $true
            $row = $t.Rows | Where-Object Key -eq 'frame_rate'; $was = $row.Value; $row.Value = '40'; Update-SettingsInfo
            "    advanced={0} (changed from default {1}); search 'frame': {2}; after editing frame_rate {3}->40: mark='{4}' save='{5}' {6}" -f $adv, $advChanged, $found, $was, $row.Mark, $ui.BtnSetSave.Content, $ui.BtnSetSave.IsEnabled
            $row.Value = $was; Update-SettingsInfo
            "    undone: changes={0} save={1}" -f (Get-SetChanges).Count, $ui.BtnSetSave.IsEnabled
        } else { "  [{0}] settings: {1}" -f $r.Name, $ui.SetInfo.Text }
    }
    # Home page
    Start-VideoCheck
    while ($script:videoJob -and -not $script:videoJob.handle.IsCompleted) { Start-Sleep -Milliseconds 200 }
    Complete-VideoCheck
    Show-Home
    "home: view=$script:view home=$($ui.HomeView.Visibility) build=$($ui.BuildView.Visibility) selected='$($ui.List.SelectedItem.Name)' clock='$($ui.ClockTime.Text) / $($ui.ClockDate.Text) / $($ui.ClockNote.Text)'"
    "    resume: '$($ui.ResumeName.Text)' '$($ui.ResumeInfo.Text -replace "`n", ' | ')' play=$($ui.BtnResume.IsEnabled)"
    "    featured: [$($ui.VodLabel.Text)] '$($ui.VodTitle.Text)' / $($ui.VodMeta.Text)"
    "    more videos: $(@($ui.VidList.ItemsSource).Count) · $($ui.VidInfo.Text)"
    $keep = $script:lstate.videosSeen
    $script:lstate.videosSeen = [string]$script:videos.videos[3].Published; $script:vidBadgeSeen = $script:lstate.videosSeen
    $ui.List.SelectedIndex = 0
    Update-VideoTab
    "    3 unseen while on a build: homeBg=$($ui.HomeBd.Background) mark=$($ui.HomeMark.Visibility) navBg=$($ui.HomeNav.Background) sidebar='$($ui.HomeSub.Text)' view=$script:view badges=$(@($ui.VidList.ItemsSource | Where-Object NewVis -eq 'Visible').Count)"
    Show-Home
    "    back on Home: sidebar='$($ui.HomeSub.Text)' seen saved=$($script:lstate.videosSeen -eq [string]$script:videos.videos[0].Published) badges kept=$(@($ui.VidList.ItemsSource | Where-Object NewVis -eq 'Visible').Count)"
    $second = $script:videos.videos[1]
    Select-Video $second
    "    picked another: [$($ui.VodLabel.Text)] '$($ui.VodTitle.Text)' list now $(@($ui.VidList.ItemsSource).Count), newest in list=$(@($ui.VidList.ItemsSource)[0].Video.Id -eq $script:videos.videos[0].Id)"
    $script:vodId = $null; Update-VideoTab
    $script:lstate.videosSeen = $keep; Save-LState    # Optional end-to-end check of the Save button on a throwaway build (set LAUNCHER_TEST_SAVE to its name).
    if ($env:LAUNCHER_TEST_SAVE) {
        $ui.List.SelectedItem = $ui.List.ItemsSource | Where-Object Name -eq $env:LAUNCHER_TEST_SAVE | Select-Object -First 1
        $ui.Tabs.SelectedItem = $ui.SettingsTab
        ($script:set.table.Rows | Where-Object Key -eq 'frame_rate').Value = '40'
        ($script:set.table.Rows | Where-Object Key -eq 'depth_of_field').Value = 'on'
        Update-SettingsInfo
        "save test: button='$($ui.BtnSetSave.Content)' enabled=$($ui.BtnSetSave.IsEnabled)"
        $ui.BtnSetSave.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        "save test: after save button='$($ui.BtnSetSave.Content)' status='$($ui.Status.Text)'"
    }
    return
}
$win.Add_ContentRendered({ Start-Check; $timer.Start() })
# Test hook: LAUNCHER_TEST_ARCADE=<png path> opens the Arcade off-screen, captures each game (<png>.<game>.png)
# after starting it, checks that leaving the page pauses the game, writes <png>.log and closes.
if ($env:LAUNCHER_TEST_ARCADE) {
    $win.Left = -20000; $win.ShowActivated = $false
    $script:scoreFile = "$env:LAUNCHER_TEST_ARCADE.scores.json"; $script:scores = Read-Scores   # never the real board
    # Nothing goes to the shared board from a test, unless LAUNCHER_TEST_ONLINE=1, and then only as ZZTEST (deleted afterwards).
    if ($env:LAUNCHER_TEST_ONLINE -eq '1') { function Get-PlayerName { 'ZZTEST' } } else { $script:scoreNoSend = $true }
    $script:at = @{ n = 0; log = @(); fs = $null; cap = $null; js = $null }
    $atTimer = New-Object Windows.Threading.DispatcherTimer; $atTimer.Interval = [TimeSpan]::FromSeconds(1)
    $atTimer.Add_Tick({
        $t = $script:at; $t.n++; $base = $env:LAUNCHER_TEST_ARCADE
        $grab = { param($name) $t.fs = [IO.File]::Create("$base.$name.png"); $t.cap = $script:gwv.CoreWebView2.CapturePreviewAsync('Png', $t.fs) }
        $run = { param($code) $t.js = $script:gwv.CoreWebView2.ExecuteScriptAsync($code) }
        try {
            switch ($t.n) {
                2 { Show-Arcade; $t.log += "arcade: view=$script:view shown=$script:gameShown arcadeView=$($ui.ArcadeView.Visibility) build=$($ui.BuildView.Visibility) selected='$($ui.List.SelectedItem.Name)'" }
                6 { $t.log += "ready=$script:gwvReady url=$($script:gwv.Source)"; & $run "document.querySelector('canvas').dispatchEvent(new MouseEvent('mousedown',{button:0,clientX:document.querySelector('canvas').getBoundingClientRect().left+60,clientY:document.querySelector('canvas').getBoundingClientRect().top+60})); JSON.stringify({opened:g.opened,started:g.started})" }
                7 { $t.log += "minesweeper after a click: $($t.js.Result)"; & $grab 'minesweeper' }
                8 { $t.fs.Close(); Open-Game 'snake' }
                10 { & $run 'start(); setTimeout(() => dispatchEvent(new KeyboardEvent("keydown",{key:"ArrowUp"})), 400); "ok"' }
                12 { & $run 'JSON.stringify({state, head: s.body[0], dir: s.dir})' }
                13 { $t.log += "snake: $($t.js.Result)"; & $grab 'snake' }
                14 { $t.fs.Close(); Open-Game 'pong' }
                16 { & $run 'start(); "ok"' }
                19 { & $run 'JSON.stringify({st, x: Math.round(g.ball.x), you: g.you, cpu: g.cpu})' }
                20 { $t.log += "pong: $($t.js.Result)"; & $grab 'pong' }
                21 { $t.fs.Close(); & $run "report({type:'score',game:'pong',variant:'hard',score:4,detail:'7–3'}); report({type:'score',game:'pong',variant:'hard',score:2,detail:'7–5'}); report({type:'score',game:'pong',variant:'easy',score:7,detail:'7–0'}); report({type:'score',game:'chess',variant:'',score:5}); 'sent'" }
                22 { $t.log += "pong board (hard): sub='$($ui.ScoreSub.Text)' variants=$($ui.ScoreVariants.Visibility) mid='$($ui.ScoreMedium.Content)' rows=$((@($ui.ScoreList.ItemsSource) | ForEach-Object { "$($_.Rank). $($_.Name) $($_.Score) [$($_.When)]" }) -join ' | ') file=$(@((Get-Content $script:scoreFile -Raw | ConvertFrom-Json).entries).Count) entries"
                     Set-ScoreVariant 0; $t.log += "pong board (easy): $((@($ui.ScoreList.ItemsSource) | ForEach-Object { "$($_.Rank). $($_.Name) $($_.Score)" }) -join ' | ')"
                     $t.log += "online: url='$(Get-ScoreUrl)' scope=$($ui.ScoreScope.Visibility) sent=$((@($script:scores) | ForEach-Object { "$($_.variant):$($_.sent)" }) -join ',') jobs=$($script:scoreJobs.Count) empty='$($ui.ScoreEmpty.Text)' note='$($ui.ScoreNote.Text)'"
                     $win.UpdateLayout(); $win.Dispatcher.Invoke([action]{}, 'Render')
                     $t.fs = [IO.File]::Create("$base.board.png"); $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$win.ActualWidth), ([int]$win.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
                     $rtb.Render($win.Content); $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb)); $enc.Save($t.fs); $t.fs.Close()
                     Show-Home }
                23 { & $run 'st' }
                24 { $t.log += "after leaving for Home: pong state=$($t.js.Result) view=$script:view arcadeView=$($ui.ArcadeView.Visibility) home=$($ui.HomeView.Visibility) racePane=$($ui.RacePane.Visibility)"; $t.fs = [IO.File]::Create("$base.home.png"); $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$win.ActualWidth), ([int]$win.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $rtb.Render($win.Content); $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb)); $enc.Save($t.fs); $t.fs.Close() }
                25 { $t.log += "online later: sent=$((@($script:scores) | ForEach-Object { "$($_.variant):$($_.sent)" }) -join ',') boards=$(($script:onlineBoards.Keys | ForEach-Object { "$_=$(@($script:onlineBoards[$_].rows).Count) rows err='$($script:onlineBoards[$_].error)'" }) -join '; ')"
                     $t.log += "race: first chips='$((@($ui.RaceList.ItemsSource)[0].Chips | ForEach-Object Text) -join ',')' link='$(@($ui.RaceList.ItemsSource)[0].Url)' rows=$(@($ui.RaceList.ItemsSource).Count) first='$(@($ui.RaceList.ItemsSource)[0].Name) $(@($ui.RaceList.ItemsSource)[0].Score)' mine='$((@($ui.RaceList.ItemsSource) | Where-Object MineVis -eq 'Visible' | ForEach-Object { "#$($_.Rank) $($_.Name)" }) -join ', ')' info='$($ui.RaceInfo.Text)'" }
            }
        } catch { $t.log += "ERROR at $($t.n): $($_.Exception.Message)" }
        [IO.File]::WriteAllLines("$base.log", [string[]]@($t.log))
        if ($t.n -ge 26) { $atTimer.Stop(); $win.Close() }
    })
    $win.Add_ContentRendered({ $atTimer.Start() })
}
# Test hook: LAUNCHER_TEST_PLAYER=<png path> plays the video of the day off-screen, captures the player, tries
# full screen and pause, writes <png>.log and closes.
if ($env:LAUNCHER_TEST_PLAYER) {
    $win.Left = -20000; $win.ShowActivated = $false
    $script:pt = @{ n = 0; log = @(); fs = $null; cap = $null }
    $ptTimer = New-Object Windows.Threading.DispatcherTimer; $ptTimer.Interval = [TimeSpan]::FromSeconds(1)
    $ptTimer.Add_Tick({
        $t = $script:pt; $t.n++
        try {
            if ($t.n -eq 2) { Start-Video; $t.log += "started: poster=$($ui.VodPoster.Visibility) player=$($ui.PlayerHost.Visibility) size=$($ui.PlayerBox.Width)x$($ui.PlayerBox.Height)" }
            if ($t.n -eq 14) { $t.log += "ready=$script:wvReady url=$($script:wv.Source)"; $t.fs = [IO.File]::Create($env:LAUNCHER_TEST_PLAYER); $t.cap = $script:wv.CoreWebView2.CapturePreviewAsync('Png', $t.fs) }
            if ($t.n -eq 16) { $t.fs.Close(); Set-PlayerFullScreen $true; $t.log += "fullscreen: host=$($ui.FullHost.Visibility) parent=$($script:wv.Parent.Name) style=$($win.WindowStyle) state=$($win.WindowState)" }
            if ($t.n -eq 18) { Set-PlayerFullScreen $false; $t.log += "windowed: parent=$($script:wv.Parent.Name) style=$($win.WindowStyle) state=$($win.WindowState)" }
            if ($t.n -eq 20) { $t.fs = [IO.File]::Create("$env:LAUNCHER_TEST_PLAYER.after.png"); $t.cap = $script:wv.CoreWebView2.CapturePreviewAsync('Png', $t.fs) }
            if ($t.n -eq 22) { $t.fs.Close(); Pause-Video; $ui.List.SelectedIndex = 0; $t.log += "left Home: view=$script:view player=$($ui.PlayerHost.Visibility)" }
            if ($t.n -eq 24) { Show-Home; Stop-Video; $t.log += "stopped: poster=$($ui.VodPoster.Visibility)" }
        } catch { $t.log += "ERROR at $($t.n): $($_.Exception.Message)" }
        [IO.File]::WriteAllLines("$($env:LAUNCHER_TEST_PLAYER).log", [string[]]@($t.log))
        if ($t.n -ge 25) { $ptTimer.Stop(); $win.Close() }
    })
    $win.Add_ContentRendered({ $ptTimer.Start() })
}
# Shut the player down on the window's own thread; left to the garbage collector it crashes PowerShell on exit.
$win.Add_Closing({ if ($script:wv) { try { $ui.PlayerHost.Child = $null; $ui.FullHost.Child = $null; $script:wv.Dispose() } catch { }; $script:wv = $null; $script:wvReady = $false } })
$win.Add_Closing({ if ($script:gwv) { try { $ui.GameHost.Child = $null; $script:gwv.Dispose() } catch { }; $script:gwv = $null; $script:gwvReady = $false } })
[void]$win.ShowDialog()
$timer.Stop()
