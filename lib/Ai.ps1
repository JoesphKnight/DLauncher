# The Qwen4 tab of Dre's Launcher: a chat with the local AI in ai\ (llama.cpp's llama-server on 127.0.0.1:8090).
# Dot-sourced by Launcher.ps1 after the window is built ($win, $ui exist). Saved chats are in ai\chats\*.json.

$script:aiRoot = Join-Path $script:LauncherRoot 'ai'
$script:aiExe = Join-Path $script:aiRoot 'llama\llama-server.exe'
$script:aiUrl = 'http://127.0.0.1:8090'
$script:chatDir = Join-Path $script:aiRoot 'chats'
$script:ai = @{
    state = 'stopped'; startedHere = $false; startAt = $null
    chat = $null            # the open chat: @{ id; title; created; updated; messages = List of @{ role; content; images } }
    stream = $null          # the answer being written: @{ ps; handle; q; ctl; box; think; raw; rawThink }
    pending = New-Object Collections.ArrayList   # screenshots waiting to be sent (base64 PNG)
    queued = $null          # a message typed while the model was still loading
    speed = $null; float = $null; view = 'launcher'
}

# ---------- The chat surface (one copy; it moves between the tab and the floating window) ----------
[xml]$chatXaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      Name="ChatSurface" TextElement.Foreground="#E3E9E1">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>

  <!-- Header: chats menu, title, model status -->
  <Grid Grid.Row="0" Name="ChatHeader" Margin="22,14,22,6" MaxWidth="980">
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Center">
      <Button Name="BtnChats" Content="☰" FontSize="16" Padding="11,4" Margin="0,0,10,0" Background="#33111814" BorderBrush="#26FFFFFF" ToolTip="Your chats"/>
      <TextBlock Name="ChatTitle" Text="New chat" FontSize="16" FontWeight="SemiBold" VerticalAlignment="Center" MaxWidth="420" TextTrimming="CharacterEllipsis"/>
    </StackPanel>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
      <Border Background="#40080C0A" CornerRadius="12" Padding="10,4" Margin="0,0,8,0" VerticalAlignment="Center">
        <StackPanel Orientation="Horizontal">
          <Ellipse Name="AiDot" Width="8" Height="8" Fill="#5A665E" VerticalAlignment="Center"/>
          <TextBlock Name="AiState" Text="Stopped" FontSize="12" Foreground="#C3CEC4" Margin="7,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
      </Border>
      <CheckBox Name="AiThink" Content="Think first" Foreground="#C3CEC4" VerticalAlignment="Center" Margin="4,0,12,0"
                ToolTip="Lets the model reason before it answers: better for hard questions, slower"/>
      <Button Name="BtnAiPower" Content="Start model" Padding="12,5" Margin="0,0,8,0" Background="#33111814" BorderBrush="#26FFFFFF"/>
      <Button Name="BtnNewChat" Content="+  New chat" Padding="12,5" Margin="0" Background="#33111814" BorderBrush="#26FFFFFF"/>
    </StackPanel>
    <Popup Name="ChatsPop" PlacementTarget="{Binding ElementName=BtnChats}" Placement="Bottom" StaysOpen="False" AllowsTransparency="True" VerticalOffset="6">
      <Border Background="#F2111814" BorderBrush="#2E3B33" BorderThickness="1" CornerRadius="12" Padding="8" Width="340">
        <DockPanel>
          <TextBlock DockPanel.Dock="Top" Text="YOUR CHATS" Foreground="#93A197" FontSize="11" FontWeight="SemiBold" Margin="8,4,0,8"/>
          <Button DockPanel.Dock="Bottom" Name="BtnChatDelete" Content="Delete selected chat" Margin="0,8,0,0" HorizontalAlignment="Stretch"/>
          <ListBox Name="ChatList" MaxHeight="420" Background="Transparent" BorderThickness="0" Foreground="#E3E9E1" ScrollViewer.HorizontalScrollBarVisibility="Disabled">
            <ListBox.ItemTemplate>
              <DataTemplate>
                <StackPanel Margin="4,3">
                  <TextBlock Text="{Binding Title}" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
                  <TextBlock Text="{Binding When}" Foreground="#93A197" FontSize="11"/>
                </StackPanel>
              </DataTemplate>
            </ListBox.ItemTemplate>
          </ListBox>
        </DockPanel>
      </Border>
    </Popup>
  </Grid>

  <!-- Messages -->
  <ScrollViewer Grid.Row="1" Name="MsgScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="22,0">
    <Grid MaxWidth="980">
      <StackPanel Name="MsgPanel" Margin="0,8,0,16"/>
      <StackPanel Name="ChatEmpty" VerticalAlignment="Center" HorizontalAlignment="Center" Margin="0,60,0,0">
        <TextBlock Text="✦" FontSize="44" Foreground="#86B86F" HorizontalAlignment="Center"/>
        <TextBlock Text="Ask Qwen4 anything" FontSize="30" FontWeight="Light" FontFamily="Segoe UI Variable Display, Segoe UI Light" HorizontalAlignment="Center" Margin="0,6,0,4"/>
        <TextBlock Name="ChatEmptyNote" Text="Runs on this PC. Nothing you type leaves it." Foreground="#AEBBB1" HorizontalAlignment="Center"/>
        <WrapPanel Name="ChatIdeas" HorizontalAlignment="Center" Margin="0,18,0,0" MaxWidth="640"/>
      </StackPanel>
    </Grid>
  </ScrollViewer>

  <!-- Input -->
  <StackPanel Grid.Row="2" Margin="22,4,22,18" MaxWidth="980">
    <WrapPanel Name="AttachPanel" Margin="0,0,0,6"/>
    <Border Background="#B30B110E" BorderBrush="#33FFFFFF" BorderThickness="1" CornerRadius="14" Padding="12,8">
      <DockPanel>
        <Button Name="BtnSend" DockPanel.Dock="Right" Content="➤" FontSize="15" Width="42" Height="36" Padding="0" Margin="8,0,0,0" VerticalAlignment="Bottom"
                Background="#6E9F5E" BorderBrush="#6E9F5E" Foreground="White" ToolTip="Send (Enter). Shift+Enter for a new line"/>
        <Button Name="BtnAttach" DockPanel.Dock="Left" Content="📎" FontSize="14" Width="36" Height="36" Padding="0" Margin="0,0,8,0" VerticalAlignment="Bottom"
                Background="Transparent" BorderThickness="0" ToolTip="Add a picture (or paste a screenshot with Ctrl+V)"/>
        <Grid>
          <TextBox Name="ChatInput" Background="Transparent" BorderThickness="0" Foreground="#E3E9E1" CaretBrush="#E3E9E1" FontSize="14"
                   AcceptsReturn="True" TextWrapping="Wrap" MaxHeight="160" VerticalScrollBarVisibility="Auto" VerticalContentAlignment="Center" MinHeight="36" Padding="0,8,0,0"/>
          <TextBlock Name="ChatHint" Text="Message Qwen4-35B, or paste a screenshot" Foreground="#7F8F84" FontSize="14" IsHitTestVisible="False" VerticalAlignment="Center" Margin="2,0,0,0"/>
        </Grid>
      </DockPanel>
    </Border>
  </StackPanel>
</Grid>
'@
$script:chatSurface = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $chatXaml))
$cs = @{}
foreach ($n in 'ChatHeader', 'BtnChats', 'ChatTitle', 'AiDot', 'AiState', 'AiThink', 'BtnAiPower', 'BtnNewChat', 'ChatsPop', 'ChatList', 'BtnChatDelete',
               'MsgScroll', 'MsgPanel', 'ChatEmpty', 'ChatEmptyNote', 'ChatIdeas', 'AttachPanel', 'BtnSend', 'BtnAttach', 'ChatInput', 'ChatHint') { $cs[$n] = $script:chatSurface.FindName($n) }
$script:cs = $cs
$ui.ChatHost.Children.Add($script:chatSurface) | Out-Null

# ---------- Tabs: the active one joins the page below it (its fill runs into the page, with curved feet) ----------
$script:tabFill = @{ L = '#111814'; Q = '#990D1210' }    # Launcher: the sidebar's colour. Qwen4: the see-through page.

function Update-TabCutout {
    # The bar's dark fill is cut away under the active tab, so the tab and the page are one piece of glass.
    $t = if ($script:ai.view -eq 'llm') { 'Q' } else { 'L' }
    $bar = $ui.TabBar; $w = $bar.ActualWidth; $h = $bar.ActualHeight
    if ($w -le 0) { return }
    try {
        $tr = $ui["Tab${t}Body"].TransformToAncestor($bar)
        $o = $tr.Transform((New-Object Windows.Point 0, 0))
        $bw = $ui["Tab${t}Body"].ActualWidth; $bh = $ui["Tab${t}Body"].ActualHeight
        $hole = New-Object Windows.Media.GeometryGroup
        $hole.FillRule = 'Nonzero'
        $hole.Children.Add((New-Object Windows.Media.RectangleGeometry ((New-Object Windows.Rect $o.X, $o.Y, $bw, ($bh + 1)), 12, 12))) | Out-Null
        $hole.Children.Add((New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect $o.X, ($o.Y + 12), $bw, ($bh - 11)))) | Out-Null
        foreach ($f in "Tab${t}FL", "Tab${t}FR") {
            $g = $ui[$f].Data.Clone(); $p = $ui[$f].TransformToAncestor($bar).Transform((New-Object Windows.Point 0, 0))
            $g.Transform = New-Object Windows.Media.TranslateTransform $p.X, ($p.Y + 0.5)
            $hole.Children.Add($g) | Out-Null
        }
        $ui.TabBarBg.Clip = New-Object Windows.Media.CombinedGeometry ('Exclude', (New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect 0, 0, $w, $h)), $hole)
    } catch { }
}

function Show-AppTab([string]$which) {
    $script:ai.view = $which
    $llm = $which -eq 'llm'
    foreach ($t in 'L', 'Q') {
        $on = ($t -eq 'Q') -eq $llm
        $fill = if ($on) { $script:tabFill[$t] } else { '#40111814' }
        $ui["Tab${t}Body"].Background = $fill
        foreach ($f in "Tab${t}FL", "Tab${t}FR") { $ui[$f].Fill = $script:tabFill[$t]; $ui[$f].Visibility = $(if ($on) { 'Visible' } else { 'Hidden' }) }
        $ui["Tab${t}Line"].Visibility = $(if ($on) { 'Visible' } else { 'Hidden' })
        $ui["Tab${t}Text"].Foreground = $(if ($on) { '#F2F5F1' } else { '#9AA79E' })
        $ui["Tab${t}Icon"].Opacity = $(if ($on) { 1 } else { 0.55 })
        [Windows.Controls.Panel]::SetZIndex($ui["Tab$t"], $(if ($on) { 2 } else { 1 }))
    }
    $ui.LauncherRoot.Visibility = $(if ($llm) { 'Collapsed' } else { 'Visible' })
    $ui.LlmView.Visibility = $(if ($llm) { 'Visible' } else { 'Collapsed' })
    if ($llm) {
        if (Get-Command Pause-Video -ErrorAction SilentlyContinue) { Pause-Video }
        if (-not $script:ai.float) { $cs.ChatInput.Focus() | Out-Null }
    }
    $win.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Loaded, [action]{ Update-TabCutout }) | Out-Null
}

foreach ($t in 'L', 'Q') {
    $ui["Tab$t"].Add_MouseLeftButtonUp({ param($s) Show-AppTab $(if ($s.Name -eq 'TabQ') { 'llm' } else { 'launcher' }) })
    $ui["Tab$t"].Add_MouseEnter({ param($s) $k = $s.Name.Substring(3); if (($k -eq 'Q') -ne ($script:ai.view -eq 'llm')) { $ui["Tab${k}Body"].Background = '#70111814' } })
    $ui["Tab$t"].Add_MouseLeave({ param($s) $k = $s.Name.Substring(3); if (($k -eq 'Q') -ne ($script:ai.view -eq 'llm')) { $ui["Tab${k}Body"].Background = '#40111814' } })
}
$ui.TabBar.Add_SizeChanged({ Update-TabCutout })
# Ctrl+Tab switches between the two
$win.Add_PreviewKeyDown({ param($s, $e)
    if ($e.Key -eq 'Tab' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { Show-AppTab $(if ($script:ai.view -eq 'llm') { 'launcher' } else { 'llm' }); $e.Handled = $true }
})

# ---------- The model (llama-server) ----------
function Get-AiProcess { Get-Process llama-server -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $script:aiExe } | Select-Object -First 1 }
function Test-AiInstalled { (Test-Path $script:aiExe) -and (Test-Path (Join-Path $script:aiRoot 'models\Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf')) }

function Test-AiHealth {
    try {
        $r = [Net.WebRequest]::Create("$script:aiUrl/health"); $r.Timeout = 500; $r.Proxy = $null
        $resp = $r.GetResponse(); $ok = [int]$resp.StatusCode -eq 200; $resp.Close(); $ok
    } catch { $false }
}

function Start-Ai {
    if (-not (Test-AiInstalled)) { throw 'The AI is not downloaded. Run ai\Download-AI.ps1 first.' }
    if (Get-AiProcess) { return }
    $game = @($script:cfg.builds | Where-Object { Get-ExeProcess $_ }) | Select-Object -First 1
    if ($game) { throw "$($game.name) is running. Close the game first: the AI and the game both need the graphics card's memory." }
    Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $script:aiRoot 'Start-AI.ps1')`"", '-NoBrowser' -WindowStyle Hidden | Out-Null
    $script:ai.startedHere = $true; $script:ai.startAt = Get-Date; $script:ai.state = 'loading'
    Update-AiStatus
}

function Stop-Ai([string]$why) {
    $p = Get-AiProcess
    if ($p) { Stop-Chat; $p | Stop-Process -Force; try { $p.WaitForExit(5000) | Out-Null } catch { } }
    $script:ai.state = 'stopped'; $script:ai.startedHere = $false; $script:ai.queued = $null
    Update-AiStatus
    if ($why) { $cs.AiState.Text = $why }
}

# Called every 2 seconds by the launcher's timer.
function Update-AiState {
    $p = Get-AiProcess
    $new = if (-not $p) { 'stopped' } elseif ($script:ai.state -eq 'ready') { 'ready' } elseif (Test-AiHealth) { 'ready' } else { 'loading' }
    if ($new -ne $script:ai.state) {
        $script:ai.state = $new; Update-AiStatus
        if ($new -eq 'ready' -and $script:ai.queued) { $q = $script:ai.queued; $script:ai.queued = $null; Send-Chat $q.text $q.images }
    } elseif ($new -eq 'loading') { Update-AiStatus }
}

function Update-AiStatus {
    $st = $script:ai.state
    $col = @{ stopped = '#5A665E'; loading = '#D8B878'; ready = '#86B86F' }[$st]
    $cs.AiDot.Fill = $col; $ui.TabQDot.Fill = $col
    $cs.AiState.Text = switch ($st) {
        'ready'   { if ($script:ai.speed) { "Ready · $([math]::Round($script:ai.speed)) tokens/s" } else { 'Ready' } }
        'loading' { $sec = if ($script:ai.startAt) { [int]((Get-Date) - $script:ai.startAt).TotalSeconds } else { 0 }; "Loading the model… $(if ($sec) { "$sec s" })" }
        default   { if (Test-AiInstalled) { 'Stopped' } else { 'Not downloaded' } }
    }
    $cs.BtnAiPower.Content = if ($st -eq 'stopped') { 'Start model' } else { 'Stop model' }
    $cs.BtnAiPower.IsEnabled = Test-AiInstalled
    $cs.ChatEmptyNote.Text = switch ($st) {
        'ready'   { 'Runs on this PC. Nothing you type leaves it.' }
        'loading' { 'Loading the model (1–2 minutes; the first time after a restart can take longer).' }
        default   { 'The model is off. Send a message (or Start model) to load it; it stops itself when you press Play.' }
    }
}

# ---------- Chats on disk ----------
function New-Chat {
    Stop-Chat
    $script:ai.chat = @{ id = (Get-Date -Format 'yyyyMMdd-HHmmss'); title = 'New chat'; created = (Get-Date).ToString('o'); updated = $null
        messages = New-Object Collections.ArrayList }
    $script:ai.pending.Clear(); Update-Attachments
    Show-Chat
}

function Save-Chat {
    $c = $script:ai.chat
    if (-not $c -or -not $c.messages.Count) { return }
    New-Item -ItemType Directory -Force $script:chatDir | Out-Null
    $c.updated = (Get-Date).ToString('o')
    $json = [pscustomobject]@{ id = $c.id; title = $c.title; created = $c.created; updated = $c.updated; messages = @($c.messages) } | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText((Join-Path $script:chatDir "$($c.id).json"), $json, (New-Object Text.UTF8Encoding $false))
}

function Get-ChatList {
    if (-not (Test-Path $script:chatDir)) { return @() }
    Get-ChildItem $script:chatDir -Filter *.json | ForEach-Object {
        try { $j = [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json
              [pscustomobject]@{ Id = $j.id; Title = $j.title; Updated = [datetime]$j.updated; When = ([datetime]$j.updated).ToString('ddd d MMM, t'); Path = $_.FullName } } catch { }
    } | Sort-Object Updated -Descending
}

function Open-Chat($path) {
    Stop-Chat
    $j = [IO.File]::ReadAllText($path) | ConvertFrom-Json
    $msgs = New-Object Collections.ArrayList
    foreach ($m in @($j.messages)) { $msgs.Add(@{ role = $m.role; content = $m.content; images = @($m.images | Where-Object { $_ }) }) | Out-Null }
    $script:ai.chat = @{ id = $j.id; title = $j.title; created = $j.created; updated = $j.updated; messages = $msgs }
    Show-Chat
}

# ---------- Drawing the conversation ----------
function Format-AiText([string]$t) {
    # Light clean-up of the model's Markdown so it reads well as plain text.
    $t = $t -replace '\*\*(.+?)\*\*', '$1' -replace '(?m)^#{1,6}\s+', '' -replace '(?m)^(\s*)[-*]\s+', '$1•  ' -replace '`([^`\n]+)`', '$1'
    $t.TrimEnd()
}

function New-TextView([string]$text, [double]$size = 14.5) {
    $tb = New-Object Windows.Controls.TextBox
    $tb.Text = $text; $tb.IsReadOnly = $true; $tb.TextWrapping = 'Wrap'; $tb.BorderThickness = 0; $tb.Background = 'Transparent'
    $tb.Foreground = '#E3E9E1'; $tb.FontSize = $size; $tb.Padding = '0'; $tb.CaretBrush = 'Transparent'
    [Windows.Controls.TextBlock]::SetLineHeight($tb, $size * 1.5)
    $tb
}

function Add-Bubble([string]$role, [string]$text, $images) {
    $cs.ChatEmpty.Visibility = 'Collapsed'
    if ($role -eq 'user') {
        $b = New-Object Windows.Controls.Border
        $b.Background = '#8C3E6B4F'; $b.BorderBrush = '#4D86B86F'; $b.BorderThickness = '1'; $b.CornerRadius = '16,16,4,16'
        $b.Padding = '14,9'; $b.Margin = '80,10,0,4'; $b.HorizontalAlignment = 'Right'
        $sp = New-Object Windows.Controls.StackPanel
        foreach ($img in @($images | Where-Object { $_ })) {
            try {
                $bi = New-Object Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.StreamSource = New-Object IO.MemoryStream (, [Convert]::FromBase64String($img)); $bi.DecodePixelWidth = 480; $bi.EndInit()
                $im = New-Object Windows.Controls.Image; $im.Source = $bi; $im.MaxWidth = 320; $im.MaxHeight = 200; $im.Margin = '0,0,0,6'; $im.HorizontalAlignment = 'Left'
                $sp.Children.Add($im) | Out-Null
            } catch { }
        }
        if ($text) { $sp.Children.Add((New-TextView $text)) | Out-Null }
        $b.Child = $sp
        $cs.MsgPanel.Children.Add($b) | Out-Null
        return $null
    }
    $wrap = New-Object Windows.Controls.StackPanel; $wrap.Margin = '0,14,60,4'
    $head = New-Object Windows.Controls.StackPanel; $head.Orientation = 'Horizontal'; $head.Margin = '0,0,0,4'
    $ic = New-Object Windows.Controls.TextBlock; $ic.Text = '✦'; $ic.Foreground = '#86B86F'; $ic.FontSize = 13
    $nm = New-Object Windows.Controls.TextBlock; $nm.Text = 'Qwen4'; $nm.Foreground = '#AEBBB1'; $nm.FontSize = 12; $nm.FontWeight = 'SemiBold'; $nm.Margin = '6,1,0,0'
    $cp = New-Object Windows.Controls.Button; $cp.Content = 'Copy'; $cp.FontSize = 11; $cp.Padding = '8,1'; $cp.Margin = '10,0,0,0'; $cp.Background = 'Transparent'; $cp.BorderThickness = 0; $cp.Foreground = '#7F8F84'
    $head.Children.Add($ic) | Out-Null; $head.Children.Add($nm) | Out-Null; $head.Children.Add($cp) | Out-Null
    $think = New-Object Windows.Controls.TextBlock; $think.Foreground = '#7F8F84'; $think.FontStyle = 'Italic'; $think.FontSize = 12.5; $think.TextWrapping = 'Wrap'; $think.Margin = '0,0,0,6'; $think.Visibility = 'Collapsed'
    $tb = New-TextView (Format-AiText $text)
    $cp.Tag = $tb; $cp.Add_Click({ param($s) try { [Windows.Clipboard]::SetText($s.Tag.Text); $s.Content = 'Copied' } catch { } })
    $wrap.Children.Add($head) | Out-Null; $wrap.Children.Add($think) | Out-Null; $wrap.Children.Add($tb) | Out-Null
    $cs.MsgPanel.Children.Add($wrap) | Out-Null
    @{ box = $tb; think = $think }
}

function Show-Chat {
    $cs.MsgPanel.Children.Clear()
    $c = $script:ai.chat
    $cs.ChatTitle.Text = $c.title
    foreach ($m in $c.messages) { [void](Add-Bubble $m.role $m.content $m.images) }
    $cs.ChatEmpty.Visibility = $(if ($c.messages.Count) { 'Collapsed' } else { 'Visible' })
    $cs.MsgScroll.ScrollToEnd()
}

# Example questions on an empty chat.
foreach ($idea in 'Why does VODKA stutter after an update?', 'Best F10 settings for an 8 GB card?', 'Explain lod_scale', 'What does this crash mean? (paste a screenshot)') {
    $bt = New-Object Windows.Controls.Button; $bt.Content = $idea; $bt.Margin = '4'; $bt.Padding = '12,6'; $bt.Background = '#40111814'; $bt.BorderBrush = '#26FFFFFF'
    $bt.Add_Click({ param($s) $cs.ChatInput.Text = ($s.Content -replace ' \(paste a screenshot\)$', ''); $cs.ChatInput.Focus() | Out-Null; $cs.ChatInput.CaretIndex = $cs.ChatInput.Text.Length })
    $cs.ChatIdeas.Children.Add($bt) | Out-Null
}

# ---------- Pictures (paste or 📎) ----------
function Add-Picture([Windows.Media.Imaging.BitmapSource]$src) {
    if ($script:ai.pending.Count -ge 3) { $cs.AiState.Text = 'Up to 3 pictures per message'; return }
    $scale = [math]::Min(1.0, 1280.0 / [math]::Max($src.PixelWidth, 1))     # big screenshots cost a lot of memory; 1280 wide is plenty
    if ($scale -lt 1) { $src = New-Object Windows.Media.Imaging.TransformedBitmap ($src, (New-Object Windows.Media.ScaleTransform $scale, $scale)) }
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($src))
    $ms = New-Object IO.MemoryStream; $enc.Save($ms)
    $script:ai.pending.Add([Convert]::ToBase64String($ms.ToArray())) | Out-Null
    Update-Attachments
}

function Update-Attachments {
    $cs.AttachPanel.Children.Clear()
    for ($i = 0; $i -lt $script:ai.pending.Count; $i++) {
        $bi = New-Object Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.StreamSource = New-Object IO.MemoryStream (, [Convert]::FromBase64String($script:ai.pending[$i])); $bi.DecodePixelWidth = 160; $bi.EndInit()
        $g = New-Object Windows.Controls.Grid; $g.Margin = '0,0,8,0'
        $bd = New-Object Windows.Controls.Border; $bd.CornerRadius = 8; $bd.ClipToBounds = $true; $bd.Width = 96; $bd.Height = 60; $bd.Background = '#1D2722'
        $im = New-Object Windows.Controls.Image; $im.Source = $bi; $im.Stretch = 'UniformToFill'; $bd.Child = $im
        $x = New-Object Windows.Controls.Button; $x.Content = '✕'; $x.FontSize = 10; $x.Width = 22; $x.Height = 22; $x.Padding = 0; $x.Margin = '0,2,2,0'
        $x.HorizontalAlignment = 'Right'; $x.VerticalAlignment = 'Top'; $x.Tag = $i
        $x.Add_Click({ param($s) $script:ai.pending.RemoveAt([int]$s.Tag); Update-Attachments })
        $g.Children.Add($bd) | Out-Null; $g.Children.Add($x) | Out-Null
        $cs.AttachPanel.Children.Add($g) | Out-Null
    }
    $cs.AttachPanel.Visibility = $(if ($script:ai.pending.Count) { 'Visible' } else { 'Collapsed' })
}

# ---------- Sending and streaming ----------
function Get-AiSystemPrompt {
    $builds = @($script:cfg.builds | ForEach-Object { "$($_.name) ($($_.folder))" }) -join '; '
    "You are Qwen4, running locally inside Dre's Launcher, a Windows launcher for PC ports of an Xbox game dump. " +
    "Installed builds: $builds. The PC has an RTX 3070 (8 GB), 32 GB RAM and an i9-12900KF. Today is $((Get-Date).ToString('dddd d MMMM yyyy')). " +
    "Be concise and practical. Plain text with short lists reads best here."
}

function Send-Chat([string]$text, $images) {
    if ($script:ai.stream) { return }
    $text = "$text".Trim()
    $images = @($images | Where-Object { $_ })
    if (-not $text -and -not $images) { return }
    $c = $script:ai.chat
    $c.messages.Add(@{ role = 'user'; content = $text; images = $images }) | Out-Null
    if ($c.title -eq 'New chat') { $t = ($text -replace '\s+', ' '); if (-not $t) { $t = 'Picture' }; $c.title = $(if ($t.Length -gt 48) { $t.Substring(0, 47) + '…' } else { $t }); $cs.ChatTitle.Text = $c.title }
    [void](Add-Bubble 'user' $text $images)
    $cs.ChatInput.Text = ''; $script:ai.pending.Clear(); Update-Attachments
    Save-Chat
    if ($script:ai.state -ne 'ready') {
        # Not loaded: start it, and send this as soon as it's ready.
        $c.messages.RemoveAt($c.messages.Count - 1)
        $script:ai.queued = @{ text = $text; images = $images }
        $cs.MsgPanel.Children.RemoveAt($cs.MsgPanel.Children.Count - 1)
        [void](Add-Bubble 'user' $text $images)
        try { if (-not (Get-AiProcess)) { Start-Ai } } catch { $ui.Status.Text = $_.Exception.Message; $cs.AiState.Text = 'Could not start'; return }
        $n = Add-Bubble 'assistant' ''
        $n.box.Text = 'Loading the model… your message is sent as soon as it''s ready.'; $n.box.Foreground = '#7F8F84'
        $script:ai.waitBox = $n
        $cs.MsgScroll.ScrollToEnd(); return
    }
    Start-ChatStream
}

function Start-ChatStream {
    $c = $script:ai.chat
    # What the model sees: the system prompt, then the conversation (newest ~24k characters; pictures only on the last 2 messages).
    $out = New-Object Collections.ArrayList; $budget = 24000; $imgLeft = 2
    for ($i = $c.messages.Count - 1; $i -ge 0; $i--) {
        $m = $c.messages[$i]
        $parts = $m.content
        if ($m.role -eq 'user' -and @($m.images).Count -and $imgLeft -gt 0) {
            $parts = @(@{ type = 'text'; text = $(if ($m.content) { $m.content } else { 'What is in this picture?' }) }) + @($m.images | ForEach-Object { @{ type = 'image_url'; image_url = @{ url = "data:image/png;base64,$_" } } })
            $imgLeft--
        }
        $budget -= "$($m.content)".Length
        if ($budget -lt 0 -and $out.Count) { break }
        $out.Insert(0, @{ role = $m.role; content = $parts })
    }
    $out.Insert(0, @{ role = 'system'; content = (Get-AiSystemPrompt) })
    $body = @{ model = 'Qwen4-35B-A3B'; stream = $true; messages = @($out); temperature = 0.7; max_tokens = 4096
               chat_template_kwargs = @{ enable_thinking = [bool]$cs.AiThink.IsChecked }; timings_per_token = $true } | ConvertTo-Json -Depth 10 -Compress

    $n = if ($script:ai.waitBox) { $w = $script:ai.waitBox; $script:ai.waitBox = $null; $w.box.Text = ''; $w.box.Foreground = '#E3E9E1'; $w } else { Add-Bubble 'assistant' '' }
    $q = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'
    $ctl = [hashtable]::Synchronized(@{ cancel = $false })
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($url, $body, $q, $ctl)
        try {
            $req = [Net.HttpWebRequest]::Create("$url/v1/chat/completions")
            $req.Method = 'POST'; $req.ContentType = 'application/json'; $req.Proxy = $null; $req.Timeout = 600000; $req.ReadWriteTimeout = 600000
            $bytes = [Text.Encoding]::UTF8.GetBytes($body); $req.ContentLength = $bytes.Length
            $rs = $req.GetRequestStream(); $rs.Write($bytes, 0, $bytes.Length); $rs.Close()
            $resp = $req.GetResponse()
            $sr = New-Object IO.StreamReader ($resp.GetResponseStream(), [Text.Encoding]::UTF8)
            while (-not $sr.EndOfStream) {
                if ($ctl.cancel) { $req.Abort(); break }
                $line = $sr.ReadLine()
                if (-not $line.StartsWith('data: ')) { continue }
                $d = $line.Substring(6)
                if ($d -eq '[DONE]') { break }
                $j = $d | ConvertFrom-Json
                $delta = $j.choices[0].delta
                if ($delta.reasoning_content) { $q.Enqueue(@('r', [string]$delta.reasoning_content)) }
                if ($delta.content) { $q.Enqueue(@('c', [string]$delta.content)) }
                if ($j.timings -and $j.timings.predicted_per_second) { $q.Enqueue(@('t', [double]$j.timings.predicted_per_second)) }
            }
            $resp.Close()
        } catch { if (-not $ctl.cancel) { $q.Enqueue(@('e', ($_.Exception.Message -split "`n")[0])) } }
        $q.Enqueue(@('done', ''))
    }).AddArgument($script:aiUrl).AddArgument($body).AddArgument($q).AddArgument($ctl)
    $script:ai.stream = @{ ps = $ps; handle = $ps.BeginInvoke(); q = $q; ctl = $ctl; box = $n.box; think = $n.think; raw = ''; rawThink = '' }
    $cs.BtnSend.Content = '■'; $cs.BtnSend.ToolTip = 'Stop answering'
    $script:aiTimer.Start()
    $cs.MsgScroll.ScrollToEnd()
}

function Stop-Chat {
    $st = $script:ai.stream
    if (-not $st) { return }
    $st.ctl.cancel = $true
    Complete-ChatStream '(stopped)'
}

function Complete-ChatStream([string]$note) {
    $st = $script:ai.stream
    if (-not $st) { return }
    $script:ai.stream = $null; $script:aiTimer.Stop()
    $txt = $st.raw.Trim()
    if ($note -and $txt) { $txt += "`n$note" } elseif ($note) { $txt = $note }
    $st.box.Text = Format-AiText $txt
    if ($st.rawThink) { $st.think.Text = "Thought for a moment. (click to show)"; $st.think.Tag = $st.rawThink; $st.think.Cursor = 'Hand'
        $st.think.Add_MouseLeftButtonUp({ param($s) if ($s.Text -like 'Thought*') { $s.Text = $s.Tag.Trim() } else { $s.Text = 'Thought for a moment. (click to show)' } }) }
    if ($txt) { $script:ai.chat.messages.Add(@{ role = 'assistant'; content = $txt; images = @() }) | Out-Null; Save-Chat }
    $cs.BtnSend.Content = '➤'; $cs.BtnSend.ToolTip = 'Send (Enter). Shift+Enter for a new line'
    Update-AiStatus
    $st.ps.Dispose() 2>$null
}

# Moves streamed text from the background request onto the screen ~16 times a second.
$script:aiTimer = New-Object Windows.Threading.DispatcherTimer
$script:aiTimer.Interval = [TimeSpan]::FromMilliseconds(60)
$script:aiTimer.Add_Tick({
    $st = $script:ai.stream
    if (-not $st) { $script:aiTimer.Stop(); return }
    $item = $null; $changed = $false; $done = $null
    while ($st.q.TryDequeue([ref]$item)) {
        switch ($item[0]) {
            'c' { $st.raw += $item[1]; $changed = $true }
            'r' { $st.rawThink += $item[1]; $st.think.Visibility = 'Visible'; $st.think.Text = 'Thinking… ' + ($st.rawThink -replace '\s+', ' ').Substring([math]::Max(0, $st.rawThink.Length - 160)) }
            't' { $script:ai.speed = $item[1] }
            'e' { $done = "(The model didn't answer: $($item[1]))" }
            'done' { if (-not $done) { $done = '' } }
        }
    }
    if ($changed) {
        $atEnd = $cs.MsgScroll.VerticalOffset -ge $cs.MsgScroll.ScrollableHeight - 40
        $st.box.Text = Format-AiText $st.raw
        if ($st.raw -and $st.think.Visibility -eq 'Visible' -and $st.think.Text -like 'Thinking*') { $st.think.Text = 'Thinking… done' }
        if ($atEnd) { $cs.MsgScroll.ScrollToEnd() }
    }
    if ($null -ne $done) { Complete-ChatStream $done }
})

# ---------- Floating window (pop out) ----------
function Show-ChatWindow {
    if ($script:ai.float) { $script:ai.float.Activate() | Out-Null; return }
    [xml]$fx = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Title="Qwen4 · Dre's Launcher" Width="520" Height="720" MinWidth="380" MinHeight="420"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="CanResizeWithGrip" ShowInTaskbar="True"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" Foreground="#E3E9E1">
  <Border CornerRadius="16" BorderBrush="#3386B86F" BorderThickness="1" Name="FloatFrame">
    <Border.Background>
      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#EB111814" Offset="0"/><GradientStop Color="#D90B110E" Offset="1"/></LinearGradientBrush>
    </Border.Background>
    <Grid>
      <Grid.RowDefinitions><RowDefinition Height="44"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <Border Name="FloatBar" Background="Transparent" CornerRadius="16,16,0,0" Cursor="SizeAll">
        <Grid Margin="14,0,8,0">
          <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
            <Border Width="22" Height="22" CornerRadius="7" Background="#3E6B4F"><TextBlock Text="✦" Foreground="White" FontSize="12" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
            <TextBlock Text="Qwen4-35B" FontWeight="SemiBold" FontSize="13.5" Margin="9,0,0,0" VerticalAlignment="Center"/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
            <ToggleButton Name="FloatPin" Content="📌" Width="32" Height="28" Margin="0,0,4,0" ToolTip="Keep on top of other windows" Background="Transparent" BorderThickness="0" Foreground="#AEBBB1"/>
            <Button Name="FloatDock" Content="⤓" Width="32" Height="28" Padding="0" Margin="0,0,4,0" ToolTip="Put it back in the launcher's tab" Background="Transparent" BorderThickness="0"/>
            <Button Name="FloatClose" Content="✕" Width="32" Height="28" Padding="0" Margin="0" ToolTip="Close (the chat goes back into the launcher)" Background="Transparent" BorderThickness="0"/>
          </StackPanel>
        </Grid>
      </Border>
      <Grid Grid.Row="1" Name="FloatHost"/>
    </Grid>
  </Border>
</Window>
'@
    $f = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $fx))
    foreach ($k in $win.Resources.Keys) { $f.Resources[$k] = $win.Resources[$k] }
    if ($win.IsVisible) { $f.Owner = $null }
    $f.FindName('FloatBar').Add_MouseLeftButtonDown({ param($s, $e) if ($e.ClickCount -eq 1) { try { $script:ai.float.DragMove() } catch { } } })
    $f.FindName('FloatPin').Add_Click({ param($s) $script:ai.float.Topmost = [bool]$s.IsChecked })
    $f.FindName('FloatDock').Add_Click({ $script:ai.float.Close() })
    $f.FindName('FloatClose').Add_Click({ $script:ai.float.Close() })
    $f.Add_Closed({ Hide-ChatWindow })
    $ui.ChatHost.Children.Remove($script:chatSurface)
    $f.FindName('FloatHost').Children.Add($script:chatSurface) | Out-Null
    $cs.ChatHeader.Margin = '14,6,14,4'; $cs.AiThink.Visibility = 'Collapsed'; $cs.BtnNewChat.Content = '+'
    $ui.PoppedNote.Visibility = 'Visible'; $ui.BtnPopOut.Content = '⤓  Bring chat back'
    $script:ai.float = $f
    if ($win.IsVisible) { $f.Left = $win.Left + $win.ActualWidth - 560; $f.Top = $win.Top + 90 }
    $f.Show(); $cs.ChatInput.Focus() | Out-Null
}

function Hide-ChatWindow {
    $f = $script:ai.float
    if (-not $f) { return }
    $script:ai.float = $null
    $f.FindName('FloatHost').Children.Remove($script:chatSurface)
    $ui.ChatHost.Children.Add($script:chatSurface) | Out-Null
    $cs.ChatHeader.Margin = '22,14,22,6'; $cs.AiThink.Visibility = 'Visible'; $cs.BtnNewChat.Content = '+  New chat'
    $ui.PoppedNote.Visibility = 'Collapsed'; $ui.BtnPopOut.Content = '⧉  Pop out chat'
    if ($f.IsVisible) { $f.Close() }
}

# ---------- Events ----------
$cs.ChatInput.Add_TextChanged({ $cs.ChatHint.Visibility = $(if ($cs.ChatInput.Text) { 'Collapsed' } else { 'Visible' }) })
$cs.ChatInput.Add_PreviewKeyDown({ param($s, $e)
    $mods = [Windows.Input.Keyboard]::Modifiers
    if ($e.Key -eq 'Return' -and $mods -ne 'Shift') { $e.Handled = $true; Invoke-Safe { Send-Chat $cs.ChatInput.Text @($script:ai.pending) } }
    elseif ($e.Key -eq 'V' -and $mods -eq 'Control' -and [Windows.Clipboard]::ContainsImage()) { $e.Handled = $true; Invoke-Safe { Add-Picture ([Windows.Clipboard]::GetImage()) } }
})
$cs.BtnSend.Add_Click({ Invoke-Safe { if ($script:ai.stream) { Stop-Chat } else { Send-Chat $cs.ChatInput.Text @($script:ai.pending) } } })
$cs.BtnAttach.Add_Click({ Invoke-Safe {
    $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Pictures|*.png;*.jpg;*.jpeg;*.bmp;*.webp'; $d.Multiselect = $true
    if ($d.ShowDialog()) { foreach ($fn in $d.FileNames) { $bi = New-Object Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.UriSource = [Uri]$fn; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); Add-Picture $bi } }
} })
$cs.BtnAiPower.Add_Click({ Invoke-Safe { if ($script:ai.state -eq 'stopped') { Start-Ai } else { Stop-Ai } } })
$cs.BtnNewChat.Add_Click({ Invoke-Safe { New-Chat } })
$cs.BtnChats.Add_Click({ $cs.ChatList.ItemsSource = @(Get-ChatList); $cs.ChatsPop.IsOpen = $true })
$cs.ChatList.Add_MouseLeftButtonUp({ $r = $cs.ChatList.SelectedItem; if ($r) { Invoke-Safe { Open-Chat $r.Path; $cs.ChatsPop.IsOpen = $false } } })
$cs.BtnChatDelete.Add_Click({ Invoke-Safe {
    $r = $cs.ChatList.SelectedItem; if (-not $r) { return }
    $cs.ChatsPop.IsOpen = $false
    $ok = [Windows.MessageBox]::Show("Delete the chat '$($r.Title)'? It goes to the Recycle Bin.", 'Delete chat', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($r.Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
    if ($script:ai.chat.id -eq $r.Id) { New-Chat }
} })
$ui.BtnPopOut.Add_Click({ Invoke-Safe { if ($script:ai.float) { Hide-ChatWindow } else { Show-ChatWindow } } })
$ui.BtnPopIn.Add_Click({ Invoke-Safe { Hide-ChatWindow; Show-AppTab 'llm' } })

# Close the floating window with the launcher; stop the model if the launcher started it.
$win.Add_Closing({
    Stop-Chat
    if ($script:ai.float) { try { $script:ai.float.Close() } catch { } }
    if ($script:ai.startedHere) { Stop-Ai }
})

New-Chat
$script:ai.state = if (Get-AiProcess) { if (Test-AiHealth) { 'ready' } else { 'loading' } } else { 'stopped' }
Update-AiStatus
Update-Attachments
