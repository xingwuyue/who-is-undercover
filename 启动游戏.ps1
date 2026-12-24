# Windows PowerShell 5.1+  ·  假面之夜
[CmdletBinding()]
# 旧快捷方式传入的 -Live 仍有效。所有入口均只支持实时对局。
param([switch]$Portrait, [switch]$Series, [switch]$Live, [switch]$PlayAndRecord)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$rootDir = $PSScriptRoot
$gameDir = Join-Path $rootDir 'client'
$settings = @{}
$serverVars = @('DEEPSEEK_API_KEY','DEEPSEEK_MODEL','OPENAI_API_KEY','OPENAI_MODEL','WD_DATA_DIR','WD_BLIND_ESTIMATE')
$voiceVars = @('DASHSCOPE_API_KEY','WD_VOICE_PROFILE','WD_VOICE_CACHE_ONLY','WD_VOICE_ENGINE','WD_COSYVOICE_ROOT','WD_VOICE_REFERENCE_FILE')
$knownVars = $serverVars + $voiceVars + @('WD_GODOT','WD_NODE','WD_PYTHON')
$ownedServices = New-Object 'System.Collections.Generic.List[System.Diagnostics.Process]'

function Read-ShowConfig {
    # 只接受简单键值，按 .env、本机加密设置、当前进程变量的顺序覆盖。
    # 禁止执行命令或展开表达式。
    $path = Join-Path $rootDir '.env'
    if ([IO.File]::Exists($path)) {
        foreach ($line in [IO.File]::ReadLines($path, [Text.Encoding]::UTF8)) {
            if ($line -notmatch '^\s*(?:export\s+)?([A-Za-z_]\w*)\s*=\s*(.*)$') { continue }
            $name = $Matches[1]
            $value = $Matches[2].Trim()
            if ($name -notin $knownVars -or $name -in @('WD_GODOT','WD_NODE','WD_PYTHON')) { continue }
            if ($value -match '^"(.*)"\s*(?:#.*)?$' -or $value -match "^'(.*)'\s*(?:#.*)?$") {
                $value = $Matches[1]
            } else {
                $value = ($value -replace '\s+#.*$', '').Trim()
            }
            if ($value) { $settings[$name] = $value }
        }
    }
    try {
        . (Join-Path $rootDir 'tools\windows\ModelVault.ps1')
        $saved = Read-MaskVault
        foreach ($name in $saved.Keys) { $settings[$name] = $saved[$name] }
    } catch {
        Write-Warning '本机模型设置无法读取，当前仅使用环境变量或 .env。请从“设置模型”重新保存。'
    }
    foreach ($name in $knownVars) {
        $value = [Environment]::GetEnvironmentVariable($name,'Process')
        if (-not [string]::IsNullOrWhiteSpace($value)) { $settings[$name] = $value }
    }
}

# 只将预期模式交给大厅，实际可用的模型由本机对局服务确认。
function Get-ShowPreset {
    if (-not $settings['DEEPSEEK_API_KEY']) { throw '请先在“设置模型”中保存 DeepSeek 密钥，每局都需要它实时出题。' }
    if ($settings['OPENAI_API_KEY']) { return 'split' }
    return 'deepseek'
}

function Find-ShowBinary([string[]]$Candidates) {
    foreach ($candidate in $Candidates) {
        if (-not $candidate) { continue }
        if ([IO.Path]::IsPathRooted($candidate)) {
            if ([IO.File]::Exists($candidate)) { return $candidate }
        } else {
            $resolved = Get-Command -Name $candidate -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($resolved -and $resolved.Source -notmatch '\\WindowsApps\\(py|python3?)\.exe$') {
                return $resolved.Source
            }
        }
    }
}

function Get-ShowGodot {
    $winget = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*\Godot_v4.7.2-stable_win64.exe'
    $preferred = Get-ChildItem -Path $winget -File -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
    Find-ShowBinary @(
        $settings['WD_GODOT'], $preferred, 'godot.exe', 'godot4.exe'
    )
}

function Start-ShowChild {
    param([string]$Program, [string]$Arguments, [string]$Work, [hashtable]$Extra, [switch]$Visible)
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $Program
    $info.WorkingDirectory = $Work
    $info.UseShellExecute = $false
    $info.CreateNoWindow = -not $Visible
    if (-not $Visible) { $info.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden }
    $info.Arguments = $Arguments
    # 模型、语音与客户端的凭据相互隔离。密钥不进入命令行、游戏画面或日志。
    foreach ($key in @($info.EnvironmentVariables.Keys)) {
        if ($key -in $knownVars -or $key -in @('WD_QA','WD_PORT','WD_VOICE_PORT','WD_PORTRAIT','WD_SERIES','WD_LIVE','WD_PRESET','WD_SHOW_MANAGED') -or $key -match '_API_KEY$') {
            $info.EnvironmentVariables.Remove($key)
        }
    }
    foreach ($key in $Extra.Keys) {
        if ($null -ne $Extra[$key]) { $info.EnvironmentVariables[$key] = [string]$Extra[$key] }
    }
    return [Diagnostics.Process]::Start($info)
}

function Test-ShowImport {
    $cache = Join-Path $gameDir '.godot\imported'
    if (-not [IO.Directory]::Exists($cache)) { return $true }
    $assets = Get-ChildItem -LiteralPath (Join-Path $gameDir 'assets') -Recurse -File
    foreach ($item in $assets) {
        if ($item.Extension -notin @('.glb','.gltf','.svg','.png','.jpg','.webp','.ttf','.otf','.ogg','.wav','.mp3')) { continue }
        $meta = $item.FullName + '.import'
        if (-not [IO.File]::Exists($meta)) { return $true }
        $found = $false
        foreach ($line in [IO.File]::ReadLines($meta)) {
            if ($line -match '^path(?:\.\w+)?="res://(\.godot/imported/[^"]+)"') {
                $resource = Join-Path $gameDir $Matches[1]
                if ([IO.File]::Exists($resource) -and [IO.File]::GetLastWriteTimeUtc($resource) -ge $item.LastWriteTimeUtc) {
                    $found = $true
                    break
                }
            }
        }
        if (-not $found) { return $true }
    }
    return $false
}

function Get-ShowService([int]$Port, [string]$App) {
    # 不跟随重定向，不经系统代理，仅检查 127.0.0.1。
    $occupied = $false
    $local = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    foreach ($listener in $local.GetActiveTcpListeners()) {
        if ($listener.Port -eq $Port -and $listener.Address.ToString() -in @('127.0.0.1','0.0.0.0','::')) {
            $occupied = $true
            break
        }
    }
    if (-not $occupied) { return 'free' }
    $response = $null
    $reader = $null
    try {
        $request = [Net.HttpWebRequest]::Create("http://127.0.0.1:$Port/health")
        $request.Proxy = $null
        $request.AllowAutoRedirect = $false
        $request.Timeout = 1200
        $request.ReadWriteTimeout = 1200
        $response = $request.GetResponse()
        $reader = New-Object IO.StreamReader($response.GetResponseStream())
        $health = ConvertFrom-Json -InputObject $reader.ReadLine()
        if ($health.app -ceq $App) {
            if ($App -eq 'mask6' -and ($health.PSObject.Properties.Name -notcontains 'freshJudge' -or $health.freshJudge -cne 'deepseek')) { return 'outdated' }
            return 'ready'
        }
    } catch {
        return 'unknown'
    } finally {
        if ($reader) { $reader.Dispose() }
        if ($response) { $response.Dispose() }
    }
    return 'unknown'
}

function Start-ShowService {
    param([int]$Port, [string]$App, [string]$Title, [string]$Program, [string]$Arguments, [string[]]$PassVars)
    $status = Get-ShowService $Port $App
    if ($status -eq 'ready') {
        Write-Host "沿用本机${Title}，退出时保持运行。"
        return
    }
    if ($status -eq 'outdated') { throw '端口 3917 正在运行旧版对局服务，请退出旧版后再试。' }
    if ($status -ne 'free') { throw "端口 $Port 正被其它程序使用，或服务未正常响应。请检查端口后重试，未终止占用进程。" }
    if (-not $Program) {
        if ($App -eq 'mask6') { throw '未找到 Node.js，无法启动实时对局服务。' }
        Write-Warning "未找到${Title}所需的运行环境，新台词将仅显示字幕。"
        return
    }
    $vars = @{}
    foreach ($name in $PassVars) { $vars[$name] = $settings[$name] }
    if ($App -eq 'mask6') {
        $vars['WD_PORT'] = $Port
        # 所需设置已由启动器分配，禁止 Node 再读 .env 中的语音凭据。
        $vars['WD_SHOW_MANAGED'] = '1'
    }
    else { $vars['WD_VOICE_PORT'] = $Port; $vars['PYTHONUTF8'] = '1' }
    try {
        $child = Start-ShowChild -Program $Program -Arguments $Arguments -Work $rootDir -Extra $vars
    } catch {
        if ($App -eq 'mask6') { throw '对局服务启动失败，请检查 Node.js 配置。' }
        Write-Warning "无法启动${Title}，新台词将仅显示字幕。"
        return
    }
    $ownedServices.Add($child)
    $elapsed = [Diagnostics.Stopwatch]::StartNew()
    $limit = if ($App -eq 'mask6-voice' -and $settings['WD_VOICE_ENGINE'] -eq 'cosy-local') { 95 } else { 12 }
    while ($elapsed.Elapsed.TotalSeconds -lt $limit -and -not $child.HasExited) {
        Start-Sleep -Milliseconds 180
        if ((Get-ShowService $Port $App) -eq 'ready') {
            Write-Host "${Title}就绪。"
            return
        }
    }
    if ((Get-ShowService $Port $App) -eq 'unknown') { throw "端口 $Port 的服务未通过校验。请检查该端口后重试。" }
    if ($App -eq 'mask6') { throw '对局服务未就绪，请检查 Node.js 版本和端口 3917。' }
    Write-Warning "${Title}不可用，新台词将仅显示字幕。"
}

$exitCode = 1
$running = $false
$single = New-Object Threading.Mutex($false, 'Local\Mask6_Show_3917_3918')
try {
    try { $running = $single.WaitOne(0) } catch [Threading.AbandonedMutexException] { $running = $true }
    if (-not $running) { throw '假面之夜已经启动，请先关闭现有窗口。' }
    Read-ShowConfig
    if (-not $settings['DEEPSEEK_API_KEY']) {
        Write-Host '每局由 DeepSeek 实时出题。请保存 DeepSeek 密钥，双模型对局还需要 OpenAI 密钥。'
        $form = Join-Path $rootDir 'tools\windows\ModelSettings.ps1'
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $form
        $settings.Clear()
        Read-ShowConfig
    }
    $preset = Get-ShowPreset
    Write-Host 'DeepSeek 每局实时出新词。按下开局后才会调用模型并计费。未开启录像。'
    $godot = Get-ShowGodot
    if (-not $godot) { throw '未找到 Godot 4.7。请安装 Godot 或指定 WD_GODOT 环境变量。' }
    if (-not [IO.File]::Exists((Join-Path $gameDir 'project.godot'))) { throw '未找到 client\project.godot，请检查项目文件。' }
    if (Test-ShowImport) {
        Write-Host '首次运行或素材已更新，正在导入资源…'
        $importer = Start-ShowChild -Program $godot -Work $gameDir -Arguments '--headless --path . --import' -Extra @{}
        $importer.WaitForExit()
        $importResult = $importer.ExitCode
        $importer.Dispose()
        if ($importResult -ne 0) { throw 'Godot 资源导入失败，请检查引擎版本和项目资源。' }
    }
    $node = Find-ShowBinary @($settings['WD_NODE'],'node.exe',(Join-Path $env:ProgramFiles 'nodejs\node.exe'))
    $python = Find-ShowBinary @(
        $settings['WD_PYTHON'], (Join-Path $rootDir '.venv\Scripts\python.exe'),
        'python.exe','python3.exe'
    )
    Start-ShowService 3917 'mask6' '对局服务' $node 'server/index.js' $serverVars
    if ($settings['WD_VOICE_ENGINE'] -eq 'cosy-local') {
        $localRoot = $settings['WD_COSYVOICE_ROOT']
        $localPython = if ($localRoot) { Join-Path $localRoot '.venv\Scripts\python.exe' }
        $python = Find-ShowBinary @($settings['WD_PYTHON'], $localPython, $python)
        $voiceVars = @('WD_VOICE_ENGINE','WD_VOICE_CACHE_ONLY','WD_COSYVOICE_ROOT','WD_VOICE_REFERENCE_FILE')
        Write-Host '正在加载六席配音，首次加载需要一点时间。'
    }
    Start-ShowService 3918 'mask6-voice' '配音服务' $python '-B tools/voice/voices.py' $voiceVars
    foreach ($name in ($serverVars + $voiceVars)) { $settings.Remove($name) }
    $clientVars = @{WD_PRESET=$preset}
    if ($Series) { $clientVars['WD_SERIES'] = '1' }
    $launchArgs = '--path .'
    if ($Portrait) {
        $clientVars['WD_PORTRAIT'] = '1'
        $height = 896
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $available = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Height
            $height = [int]([Math]::Floor([Math]::Min($available - 82,1280)/16)*16)
        } catch { }
        $width = [int]($height*9/16)
        $launchArgs += " --windowed --resolution ${width}x${height}"
    }
    if ($PlayAndRecord) { $launchArgs += ' -- --play-and-record' }
    Write-Host '正在打开《谁是卧底 · 假面之夜》。游戏退出后将自动回收本次启动的服务。'
    $game = Start-ShowChild -Program $godot -Arguments $launchArgs -Work $gameDir -Extra $clientVars -Visible
    while (-not $game.WaitForExit(500)) { }
    $exitCode = $game.ExitCode
    $game.Dispose()
    if ($exitCode -ne 0) { Write-Warning "Godot 异常退出，返回码 $exitCode" }
} catch {
    # 只把本脚本定义的固定提示显示给用户。第三方异常可能含有路径或环境变量。
    if ($_.Exception -is [Management.Automation.RuntimeException] -and $_.Exception.Message -match '^(端口 |假面之夜已经|未找到 |Godot 资源|请先在|对局服务)') {
        Write-Host $_.Exception.Message -ForegroundColor Red
    } else {
        Write-Host ('启动失败，请检查依赖或配置。脚本行号 ' + $_.InvocationInfo.ScriptLineNumber) -ForegroundColor Red
    }
} finally {
    foreach ($child in $ownedServices) {
        try {
            # 仅使用当前脚本保留的子进程句柄，绝不按名称或端口清理进程。
            if (-not $child.HasExited) { $child.Kill(); [void]$child.WaitForExit(2500) }
        } catch { Write-Warning '本次启动的服务未能正常退出。' }
        finally { $child.Dispose() }
    }
    if ($running) { $single.ReleaseMutex() }
    $single.Dispose()
}
exit $exitCode


