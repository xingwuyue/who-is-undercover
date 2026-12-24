# Windows PowerShell 5.1+ · Windows DPAPI, scoped to the signed-in user.
# Only the two model providers belong here. No voice, process or executable settings.
function Get-MaskVaultPath {
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    if (-not $local) { throw '未找到当前用户的应用数据目录。' }
    return [IO.Path]::Combine($local, 'Mask6', 'players.v1.bin')
}

function Test-MaskModelField([string]$Name, [string]$Value) {
    switch -Regex ($Name) {
        '^(OPENAI|DEEPSEEK)_MODEL$' {
            return $Value -cmatch '^[A-Za-z0-9_./:-]{1,120}\z' -and $Value -notmatch '^(sk|rk)-'
        }
        '^(OPENAI|DEEPSEEK)_API_KEY$' { return $Value -cmatch '^[!-~]{1,4096}\z' }
        default { return $false }
    }
}

function Read-MaskVault([string]$Path = (Get-MaskVaultPath)) {
    $result = @{}
    if (-not [IO.File]::Exists($Path)) { return $result }
    Add-Type -AssemblyName System.Security
    $clear = $null
    try {
        $cipher = [IO.File]::ReadAllBytes($Path)
        $clear = [Security.Cryptography.ProtectedData]::Unprotect($cipher, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        $doc = ConvertFrom-Json -InputObject ([Text.Encoding]::UTF8.GetString($clear))
        if ($doc -isnot [pscustomobject]) { throw 'Invalid format' }
        foreach ($field in $doc.PSObject.Properties) {
            if ($field.Value -isnot [string] -or -not (Test-MaskModelField $field.Name $field.Value)) { throw 'Invalid setting' }
            $result[$field.Name] = $field.Value
        }
        return $result
    } catch {
        throw '无法读取本机模型设置。请使用保存时的 Windows 账户。'
    } finally {
        if ($clear) { [Array]::Clear($clear,0,$clear.Length) }
    }
}

function Save-MaskVault([hashtable]$Fields, [string]$Path = (Get-MaskVaultPath)) {
    if ($null -eq $Fields) { throw '未提供设置。' }
    foreach ($key in $Fields.Keys) {
        if ($Fields[$key] -isnot [string] -or -not (Test-MaskModelField $key $Fields[$key])) { throw '模型设置格式错误。' }
    }
    if (-not $Fields.Count) {
        if ([IO.File]::Exists($Path)) { [IO.File]::Delete($Path) }
        return
    }
    Add-Type -AssemblyName System.Security
    $folder = [IO.Path]::GetDirectoryName($Path)
    [void][IO.Directory]::CreateDirectory($folder)
    $stage = [IO.Path]::Combine($folder,[IO.Path]::GetRandomFileName())
    $clear = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Fields -Compress))
    try {
        $cipher = [Security.Cryptography.ProtectedData]::Protect($clear, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        [IO.File]::WriteAllBytes($stage,$cipher)
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($stage,$Path,[NullString]::Value) }
        else { [IO.File]::Move($stage,$Path) }
    } finally {
        [Array]::Clear($clear,0,$clear.Length)
        if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) }
    }
}
