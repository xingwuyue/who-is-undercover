# Windows PowerShell 5.1 · 独立本机设置窗口，不接入直播画面。
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
. (Join-Path $PSScriptRoot 'ModelVault.ps1')

function New-MaskModelWindow {
    $panel = @'
      <Border CornerRadius="10" Background="#191D24" BorderBrush="#383E47" BorderThickness="1" Padding="20,16" Margin="0,0,0,12">
        <StackPanel>
          <DockPanel Margin="0,0,0,13">
            <CheckBox Name="PREFIXClear" DockPanel.Dock="Right" VerticalAlignment="Center" Foreground="#CBC8C2" Content="清除此项" FontSize="13"/>
            <TextBlock Text="PROVIDER" Foreground="#F8E5BE" FontSize="19" FontWeight="DemiBold"/>
            <TextBlock Name="PREFIXState" Margin="14,0,0,0" Foreground="#B8C3D0" FontSize="13" VerticalAlignment="Center"/>
          </DockPanel>
          <Grid>
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="90"/>
              <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
            <Grid.RowDefinitions><RowDefinition Height="42"/><RowDefinition Height="46"/></Grid.RowDefinitions>
            <TextBlock Text="API 密钥" VerticalAlignment="Center"/>
            <Border Grid.Column="1" Style="{StaticResource Field}">
              <Grid>
                <PasswordBox Name="PREFIXKey" MaxLength="4096" AutomationProperties.Name="PROVIDER API 密钥"/>
                <TextBlock Name="PREFIXHint" Margin="10,0" Style="{StaticResource Placeholder}" Text="粘贴 API 密钥"/>
              </Grid>
            </Border>
            <TextBlock Grid.Row="1" Text="模型名称" VerticalAlignment="Center"/>
            <Border Grid.Column="1" Grid.Row="1" Style="{StaticResource Field}">
              <Grid>
                <TextBox Name="PREFIXModel" MaxLength="120" SpellCheck.IsEnabled="False" AutomationProperties.Name="PROVIDER 模型名称"/>
                <TextBlock Name="PREFIXDefault" Margin="10,0" Text="留空沿用配置，默认 DEFAULTID">
                  <TextBlock.Style>
                    <Style TargetType="TextBlock" BasedOn="{StaticResource Placeholder}">
                      <Setter Property="Visibility" Value="Collapsed"/>
                      <Style.Triggers><DataTrigger Binding="{Binding Text, ElementName=PREFIXModel}" Value=""><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers>
                    </Style>
                  </TextBlock.Style>
                </TextBlock>
              </Grid>
            </Border>
          </Grid>
        </StackPanel>
      </Border>
'@
    $markup = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="假面之夜 · 模型设置" Width="636" SizeToContent="Height" ResizeMode="CanMinimize"
        WindowStartupLocation="CenterScreen" FontFamily="Microsoft YaHei UI" FontSize="14"
        Foreground="#F1F0EC" Background="#0D1015" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style x:Key="Field" TargetType="Border">
      <Setter Property="Height" Value="36"/><Setter Property="CornerRadius" Value="5"/>
      <Setter Property="Background" Value="#0D1015"/><Setter Property="BorderThickness" Value="1"/>
      <Setter Property="BorderBrush" Value="#3F4550"/>
      <Style.Triggers><Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="#E7C180"/></Trigger></Style.Triggers>
    </Style>
    <Style x:Key="Edit" TargetType="Control">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="#FFF6E7"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/><Setter Property="Padding" Value="8,0"/>
      <Setter Property="BorderThickness" Value="0"/><Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontSize" Value="16"/>
      <Style.Triggers><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.35"/></Trigger></Style.Triggers>
    </Style>
    <Style TargetType="PasswordBox" BasedOn="{StaticResource Edit}"><Setter Property="CaretBrush" Value="#FFF8EC"/></Style>
    <Style TargetType="TextBox" BasedOn="{StaticResource Edit}"><Setter Property="CaretBrush" Value="#FFF8EC"/></Style>
    <Style x:Key="Placeholder" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#969FAF"/><Setter Property="FontSize" Value="13"/>
      <Setter Property="VerticalAlignment" Value="Center"/><Setter Property="IsHitTestVisible" Value="False"/>
    </Style>
    <Style TargetType="Button">
      <Setter Property="Width" Value="108"/><Setter Property="Height" Value="38"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border Name="Frame" Background="{TemplateBinding Background}" CornerRadius="6" BorderBrush="#827258" BorderThickness="1">
            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Frame" Property="Opacity" Value="0.86"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="White"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <ScrollViewer VerticalScrollBarVisibility="Auto">
    <StackPanel Margin="28,22,28,24">
      <TextBlock Text="模型设置" Foreground="#F9E3B9" FontSize="24" FontWeight="DemiBold"/>
      <TextBlock Margin="0,6,0,18" Text="密钥由当前 Windows 用户加密保存。这里只保存设置，不会发起请求。" Foreground="#C3C7CC" FontSize="13"/>
      <!-- PROVIDERS -->
      <TextBlock Text="优先顺序为环境变量、本机设置、.env。清除仅影响本机设置。" TextWrapping="Wrap" Foreground="#BCC1CA" FontSize="13"/>
      <TextBlock Text="DeepSeek 每局出新词，保存后请重启游戏。" Margin="0,4,0,0" Foreground="#BCC1CA" FontSize="13"/>
      <DockPanel Margin="0,17,0,0">
        <Button DockPanel.Dock="Right" Name="Save" IsDefault="True" Background="#E9C38B" Foreground="#201810" FontWeight="DemiBold" Content="保存"/>
        <Button DockPanel.Dock="Right" Margin="0,0,12,0" Name="Cancel" IsCancel="True" Background="#1F232B" Foreground="#F0EDE8" Content="取消"/>
        <TextBlock Name="Message" FontSize="13" VerticalAlignment="Center" Foreground="#FFAB97" Margin="0,0,12,0" TextWrapping="Wrap"/>
      </DockPanel>
    </StackPanel>
  </ScrollViewer>
</Window>
'@
    $oa = $panel.Replace('PREFIX','OPENAI').Replace('PROVIDER','OpenAI').Replace('DEFAULTID','gpt-5.4-mini')
    $ds = $panel.Replace('PREFIX','DEEPSEEK').Replace('PROVIDER','DeepSeek').Replace('DEFAULTID','deepseek-flash')
    $window = [Windows.Markup.XamlReader]::Parse($markup.Replace('<!-- PROVIDERS -->', $oa + $ds))
    $window.MaxHeight = [Windows.SystemParameters]::WorkArea.Height
    return $window
}

function Set-MaskModelFields($Window, [hashtable]$Values) {
    foreach ($id in @('OPENAI','DEEPSEEK')) {
        $known = $Values.ContainsKey($id + '_API_KEY')
        $status = $Window.FindName($id+'State')
        $status.Text = if ($known) { '本机已保存密钥' } else { '本机未保存密钥' }
        $selection = [string]$Values[$id+'_MODEL']
        if ($known -and $id -eq 'OPENAI' -and $selection -eq 'gpt-6.3-astra') { $status.Text += ' · 推理强度 中' }
        if ($known -and $id -eq 'DEEPSEEK' -and ($selection -eq 'deepseek-flash' -or -not $selection)) { $status.Text += ' · 推理强度 高' }
        $status.Foreground = if ($known) { '#99DCC2' } else { '#B8C3D0' }
        $Window.FindName($id+'Clear').IsChecked = $false
        $Window.FindName($id+'Key').Clear()
        $Window.FindName($id+'Hint').Text = if ($known) { '留空保留原密钥，粘贴新密钥可替换' } else { '粘贴 API 密钥' }
        $Window.FindName($id+'Model').Text = [string]$Values[$id+'_MODEL']
    }
}

function Save-MaskModelWindow($Window) {
    $message = $Window.FindName('Message')
    $message.Foreground = '#FFAB97'
    $message.Text = ''
    try {
        $values = Read-MaskVault -Path $Window.Tag
    } catch {
        $decision = [Windows.MessageBox]::Show($Window, '无法读取旧设置。要用本次输入替换原来的本机设置吗？', '模型设置', 'YesNo', 'Warning', 'No')
        if ($decision -ne 'Yes') { return }
        $values = @{}
    }
    foreach ($id in @('OPENAI','DEEPSEEK')) {
        $keyName = $id + '_API_KEY'
        $modelName = $id + '_MODEL'
        if ($Window.FindName($id+'Clear').IsChecked) {
            $values.Remove($keyName)
            $values.Remove($modelName)
            continue
        }
        $modelBox = $Window.FindName($id+'Model')
        $model = $modelBox.Text.Trim()
        if ($model -and -not (Test-MaskModelField $modelName $model)) {
            $message.Text = '请确认模型名称。密钥应填入上方的密钥框。'
            [void]$modelBox.Focus()
            return
        }
        if ($model) { $values[$modelName] = $model }
        else { $values.Remove($modelName) }
        $keyBox = $Window.FindName($id+'Key')
        if ($keyBox.SecurePassword.Length) {
            $key = $keyBox.Password.Trim()
            if (-not (Test-MaskModelField $keyName $key)) {
                $message.Text = '请只填写 API 密钥，去掉空格和 Bearer 前缀。'
                [void]$keyBox.Focus()
                return
            }
            $values[$keyName] = $key
        }
    }
    Save-MaskVault -Fields $values -Path $Window.Tag
    Set-MaskModelFields $Window $values
    $message.Foreground = '#99DCC2'
    $message.Text = '已保存，请重启游戏。'
    $Window.FindName('Cancel').Content = '关闭'
}

function Initialize-MaskModelWindow($Window, [string]$Path) {
    $Window.Tag = $Path
    try {
        $existing = Read-MaskVault -Path $Path
    } catch {
        $existing = @{}
        $Window.FindName('Message').Text = '旧设置无法读取。请核对 Windows 账户。'
    }
    Set-MaskModelFields $Window $existing
    $reset = {
        param($control, $eventArgs)
        $view = [Windows.Window]::GetWindow($control)
        $view.FindName('Message').Text = ''
        $view.FindName('Cancel').Content = '取消'
    }
    foreach ($id in @('OPENAI','DEEPSEEK')) {
        $Window.FindName($id+'Model').Add_TextChanged($reset)
        # Refuse an accidental key paste before it appears in a visible model field.
        [Windows.DataObject]::AddPastingHandler($Window.FindName($id+'Model'), {
            param($control, $eventArgs)
            $format = [Windows.DataFormats]::UnicodeText
            $candidate = [string]$eventArgs.DataObject.GetData($format)
            if ($candidate.Trim() -match '^(?:Bearer\s+)?(?:sk|rk)-' -or $candidate.Length -gt 120) {
                $eventArgs.CancelCommand()
                $warning = [Windows.Window]::GetWindow($control).FindName('Message')
                $warning.Foreground = '#FFAB97'
                $warning.Text = '此处只填模型名称。请把密钥粘贴到上方密钥框。'
            }
        })
        $Window.FindName($id+'Key').Add_PasswordChanged($reset)
        $Window.FindName($id+'Key').Add_PasswordChanged({
            param($control, $eventArgs)
            $view = [Windows.Window]::GetWindow($control)
            $prefix = $control.Name -replace 'Key$',''
            $view.FindName($prefix+'Hint').Visibility = if ($control.SecurePassword.Length) { 'Collapsed' } else { 'Visible' }
        })
        $toggle = $Window.FindName($id+'Clear')
        $toggle.Add_Checked($reset)
        $toggle.Add_Unchecked($reset)
        $toggleChange = {
            param($control, $eventArgs)
            $view = [Windows.Window]::GetWindow($control)
            $prefix = $control.Name -replace 'Clear$',''
            foreach ($suffix in @('Key','Model')) { $view.FindName($prefix+$suffix).IsEnabled = -not $control.IsChecked }
            $view.FindName($prefix+'Hint').Opacity = if ($control.IsChecked) { 0.4 } else { 1.0 }
            $view.FindName($prefix+'Default').Opacity = if ($control.IsChecked) { 0.4 } else { 1.0 }
        }
        $toggle.Add_Checked($toggleChange)
        $toggle.Add_Unchecked($toggleChange)
    }
    $Window.FindName('Save').Add_Click({
        param($control, $eventArgs)
        $view = [Windows.Window]::GetWindow($control)
        try { Save-MaskModelWindow $view }
        catch { $view.FindName('Message').Text = '保存失败，请检查本机应用数据目录的权限。' }
    })
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $dialog = New-MaskModelWindow
        Initialize-MaskModelWindow $dialog (Get-MaskVaultPath)
        [void]$dialog.ShowDialog()
    } catch {
        [void][Windows.MessageBox]::Show('设置窗口无法打开，请检查项目文件是否完整。','假面之夜 · 模型设置','OK','Error')
        exit 1
    }
}
