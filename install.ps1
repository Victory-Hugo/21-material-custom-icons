<#
  Material Icon Theme 自定义文件夹/文件图标 —— Windows 安装脚本（PowerShell 5.1+ / 7+）

  无需提前 clone 仓库，在 PowerShell 中执行：
    irm https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.ps1 -OutFile $env:TEMP\mci.ps1; powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\mci.ps1

  已下载仓库时：双击 install.cmd，或
    powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1

  参数：
    -Yes                 跳过所有确认，安装到全部检测到的位置
    -Source <目录>       使用本地仓库目录作为图标来源（默认：脚本所在目录，否则从 GitHub 下载）
    -Ref <分支/标签>     从 GitHub 下载的版本（默认 main）
    -ExtensionsDir <目录> 手动指定扩展目录（需与 -SettingsPath 一起使用）
    -SettingsPath <文件> 手动指定 settings.json
#>
[CmdletBinding()]
param(
    [switch]$Yes,
    [string]$Source,
    [string]$Ref = 'main',
    [string]$ExtensionsDir,
    [string]$SettingsPath
)

$ErrorActionPreference = 'Stop'
$Repo = 'Victory-Hugo/21-material-custom-icons'
$ExtId = 'pkief.material-icon-theme'
$IconDirName = 'material-custom-icons'
# 主题对两类图标的路径拼接方式不同（见插件 dist\extension\desktop\extension.cjs）：
# - 文件夹：<插件>\dist\./../icons/folder-<值>.svg：值的第一个 "../" 与前缀拼成 "folder-.."，
#   其后 3 个 ".." 依次抵消 folder-..、icons、插件目录，因此需要 4 个 "../"
# - 文件：  <插件>\dist\./../icons/<值>.svg：2 个 ".." 抵消 icons、插件目录，因此需要 2 个 "../"
$Sections = @(
    @{ Sect = 'folders'; Key = 'material-icon-theme.folders.associations'; Prefix = "../../../../$IconDirName/"; Label = '文件夹' },
    @{ Sect = 'files';   Key = 'material-icon-theme.files.associations';   Prefix = "../../$IconDirName/";       Label = '文件' }
)
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

function Info($m) { Write-Host "[信息] $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "[成功] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "[警告] $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host "[错误] $m" -ForegroundColor Red; exit 1 }

function Confirm-Step($msg) {
    if ($Yes) { return $true }
    $a = Read-Host "$msg [y/N]"
    return ($a -match '^(y|yes|是)$')
}

# ---------------------------------------------------------------- JSONC 工具
function Remove-JsoncComments([string]$t) {
    # 注释替换为空格（保留换行与字符位置）
    $c = $t.ToCharArray(); $n = $c.Length; $i = 0; $inStr = $false
    while ($i -lt $n) {
        $ch = $c[$i]
        if ($inStr) {
            if ($ch -eq '\') { $i += 2; continue }
            if ($ch -eq '"') { $inStr = $false }
        } elseif ($ch -eq '"') { $inStr = $true }
        elseif ($ch -eq '/' -and $i + 1 -lt $n -and $c[$i + 1] -eq '/') {
            while ($i -lt $n -and $c[$i] -ne "`n") { $c[$i] = ' '; $i++ }
            continue
        } elseif ($ch -eq '/' -and $i + 1 -lt $n -and $c[$i + 1] -eq '*') {
            $end = $t.IndexOf('*/', $i + 2); if ($end -lt 0) { $end = $n } else { $end += 2 }
            for ($j = $i; $j -lt $end; $j++) { if ($c[$j] -ne "`n") { $c[$j] = ' ' } }
            $i = $end; continue
        }
        $i++
    }
    return -join $c
}

function ConvertFrom-Jsonc([string]$t) {
    $s = Remove-JsoncComments $t
    $s = [regex]::Replace($s, ',(\s*[}\]])', '$1')
    if (-not $s.Trim()) { $s = '{}' }
    try {
        Add-Type -AssemblyName System.Web.Extensions -ErrorAction Stop
        $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
        $ser.MaxJsonLength = [int]::MaxValue
        return $ser.DeserializeObject($s)   # 区分大小写的有序字典
    } catch [System.IO.FileNotFoundException] {
        return ($s | ConvertFrom-Json)      # PowerShell 7
    } catch [System.Management.Automation.RuntimeException] {
        if ($_.Exception.Message -match 'System.Web.Extensions') { return ($s | ConvertFrom-Json) }
        throw
    }
}

function Get-Pairs($obj) {
    $list = New-Object System.Collections.Generic.List[object]
    if ($null -eq $obj) { return ,$list }
    if ($obj -is [System.Collections.IDictionary]) {
        foreach ($k in $obj.Keys) { $list.Add(@($k, $obj[$k])) }
    } elseif ($obj -is [psobject]) {
        foreach ($p in $obj.PSObject.Properties) { $list.Add(@($p.Name, $p.Value)) }
    }
    return ,$list
}

function Get-StringEnd([string]$s, [int]$i) {
    $i++
    while ($s[$i] -ne '"') { if ($s[$i] -eq '\') { $i += 2 } else { $i++ } }
    return $i + 1
}

function Get-ValueEnd([string]$s, [int]$i) {
    $ch = $s[$i]
    if ($ch -eq '"') { return (Get-StringEnd $s $i) }
    if ($ch -eq '{' -or $ch -eq '[') {
        $depth = 0
        while ($true) {
            $ch = $s[$i]
            if ($ch -eq '"') { $i = Get-StringEnd $s $i; continue }
            if ($ch -eq '{' -or $ch -eq '[') { $depth++ }
            elseif ($ch -eq '}' -or $ch -eq ']') { $depth--; if ($depth -eq 0) { return $i + 1 } }
            $i++
        }
    }
    $m = [regex]::new('[^,}\]\s]*').Match($s, $i)
    return $m.Index + $m.Length
}

function Find-KeyValue([string]$s, [string]$key) {
    $depth = 0; $i = 0; $n = $s.Length
    while ($i -lt $n) {
        $ch = $s[$i]
        if ($ch -eq '"') {
            $end = Get-StringEnd $s $i
            if ($depth -eq 1 -and $s.Substring($i, $end - $i) -eq ('"' + $key + '"')) {
                $j = $end
                while ([char]::IsWhiteSpace($s[$j])) { $j++ }
                if ($s[$j] -eq ':') {
                    $j++
                    while ([char]::IsWhiteSpace($s[$j])) { $j++ }
                    return @($j, (Get-ValueEnd $s $j))
                }
            }
            $i = $end; continue
        }
        if ($ch -eq '{' -or $ch -eq '[') { $depth++ }
        elseif ($ch -eq '}' -or $ch -eq ']') { $depth-- }
        $i++
    }
    return $null
}

function ConvertTo-JsonString([string]$v) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($ch in $v.ToCharArray()) {
        switch ($ch) {
            '"'  { [void]$sb.Append('\"') }
            '\'  { [void]$sb.Append('\\') }
            "`n" { [void]$sb.Append('\n') }
            "`r" { [void]$sb.Append('\r') }
            "`t" { [void]$sb.Append('\t') }
            default { if ([int]$ch -lt 32) { [void]$sb.AppendFormat('\u{0:x4}', [int]$ch) } else { [void]$sb.Append($ch) } }
        }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

# 合并单个 associations 键，返回 @(新文本, 条目数)
function Merge-Key([string]$text, [string]$AssocKey, $managedPairs, [string]$Prefix) {
    $s = Remove-JsoncComments $text
    $loc = Find-KeyValue $s $AssocKey

    # 现有条目（保持顺序）
    $keys = New-Object System.Collections.Generic.List[string]
    $vals = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    if ($loc) {
        $old = ConvertFrom-Jsonc $text.Substring($loc[0], $loc[1] - $loc[0])
        foreach ($p in (Get-Pairs $old)) {
            $k = [string]$p[0]; $v = $p[1]
            if ($v -is [string] -and $v -match '^(?:\.\./)+(?:icons|material-custom-icons)/((?:folder|file)-[\w-]+)$') {
                $v = $Prefix + $Matches[1]
            }
            if (-not $vals.ContainsKey("=$k")) { $keys.Add($k) }
            $vals["=$k"] = $v
        }
    }
    foreach ($p in $managedPairs) {
        $folder = [string]$p[0]
        $hit = $null
        foreach ($k in $keys) { if ($k.ToLowerInvariant() -eq $folder.ToLowerInvariant()) { $hit = $k; break } }
        if (-not $hit) { $hit = $folder; $keys.Add($hit) }
        $vals["=$hit"] = $Prefix + [string]$p[1]
    }

    $m = [regex]::Match($text, '(?m)^([ \t]+)"')
    $ind = "`t"; if ($m.Success) { $ind = $m.Groups[1].Value }
    $lines = foreach ($k in $keys) { "$ind$ind$(ConvertTo-JsonString $k): $(ConvertTo-JsonString ([string]$vals["=$k"]))" }
    $block = "{`n" + ($lines -join ",`n") + "`n$ind}"

    if ($loc) {
        $new = $text.Substring(0, $loc[0]) + $block + $text.Substring($loc[1])
    } else {
        $close = $s.TrimEnd().LastIndexOf('}')
        if ($close -lt 0) { throw 'settings.json 不是一个 JSON 对象' }
        $k = $close - 1
        while ($k -ge 0 -and [char]::IsWhiteSpace($s[$k])) { $k-- }
        $sep = ','; if ($s[$k] -eq '{' -or $s[$k] -eq ',') { $sep = '' }
        $new = $text.Substring(0, $k + 1) + "$sep`n$ind`"$AssocKey`": $block" + $text.Substring($k + 1)
    }
    return @($new, $keys.Count)
}

function Merge-Settings([string]$path, $managed) {
    $raw = ''
    if (Test-Path -LiteralPath $path) {
        $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
        if ($raw.Length -gt 0 -and $raw[0] -eq [char]0xFEFF) { $raw = $raw.Substring(1) }
    }
    try { $null = ConvertFrom-Jsonc $raw } catch {
        $msg = $_.Exception.Message
        $short = ($msg -split '\s*\(\d+\):')[0]   # 原始报错会附带整份文件内容，只保留说明部分
        Write-Host "[错误] 无法解析 $path ：$short" -ForegroundColor Red
        # JavaScriptSerializer 报错含字符位置 "(N)"；去注释时保留了字符位置，可直接换算行号
        $pm = [regex]::Matches($msg, '\((\d+)\)')
        if ($pm.Count -gt 0) {
            $pos = [Math]::Min([int]$pm[$pm.Count - 1].Groups[1].Value, $raw.Length)
            $lineNo = ([regex]::Matches($raw.Substring(0, $pos), "`n")).Count + 1
            $lines = $raw -split "`r?`n"
            Write-Host "       出错位置：约第 $lineNo 行，附近内容："
            for ($n = [Math]::Max(1, $lineNo - 3); $n -le [Math]::Min($lines.Count, $lineNo + 1); $n++) {
                $mark = '  '; if ($n -eq $lineNo) { $mark = '>>' }
                Write-Host ("       {0} {1,5} | {2}" -f $mark, $n, $lines[$n - 1])
            }
            if (-not $raw.Substring($pos).Trim()) {
                $mk = Remove-JsoncComments $raw
                $depth = ($mk.ToCharArray() | Where-Object { $_ -eq '{' }).Count - ($mk.ToCharArray() | Where-Object { $_ -eq '}' }).Count
                Write-Host "       诊断：文件在此处意外结束，括号未闭合（缺少约 $([Math]::Max($depth, 1)) 个 }）。通常是文件末尾少了最后的 }，在文件最后补上即可。"
                Write-Host '       文件未被修改。修正后重新运行即可。'
                return $false
            }
        }
        Write-Host '       常见原因：上一行末尾缺少逗号 ,；多了/少了括号 { } [ ]；字符串引号未闭合；Windows 路径中的 \ 未写成 \\。'
        Write-Host '       提示：在编辑器中打开该文件，有红色波浪线的地方就是需要修正之处。'
        Write-Host '       文件未被修改。修正上述语法后重新运行即可。'
        return $false
    }
    $new = $raw
    if (-not $new.Trim()) { $new = "{`n}`n" }
    $done = @()
    try {
        foreach ($sec in $Sections) {
            $pairs = $managed[$sec.Sect]
            if (-not $pairs -or $pairs.Count -eq 0) { continue }
            $r = Merge-Key $new $sec.Key $pairs $sec.Prefix
            $new = $r[0]
            $done += @{ Key = $sec.Key; Label = $sec.Label; Count = $r[1] }
        }
    } catch {
        Write-Host "[错误] 处理 $path 失败：$($_.Exception.Message)" -ForegroundColor Red
        return $false
    }

    if ($new -eq $raw) { Ok "settings 已是最新，无需修改：$path"; return $true }

    $backup = $null
    if (Test-Path -LiteralPath $path) {
        $backup = "$path.bak-" + (Get-Date -Format 'yyyyMMddHHmmss')
        Copy-Item -LiteralPath $path -Destination $backup -Force
    } else {
        $dir = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    }
    [System.IO.File]::WriteAllText($path, $new, $Utf8NoBom)
    try {
        $chk = ConvertFrom-Jsonc ([System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8))
        $present = @(foreach ($p in (Get-Pairs $chk)) { [string]$p[0] })
        foreach ($d in $done) { if ($present -notcontains $d.Key) { throw "写入后未找到 $($d.Key)" } }
    } catch {
        if ($backup) { Copy-Item -LiteralPath $backup -Destination $path -Force }
        Write-Host "[错误] 写入后校验失败，已回滚：$($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
    Ok ("已写入 " + (($done | ForEach-Object { "$($_.Label)关联 $($_.Count) 条" }) -join '，') + " -> $path")
    if ($backup) { Write-Host "       原文件备份：$backup" }
    return $true
}

# ---------------------------------------------------------------- 搜索
$Editors = @(
    @{ Name = 'Positron';         Dir = '.positron';        App = 'Positron' },
    @{ Name = 'VS Code';          Dir = '.vscode';          App = 'Code' },
    @{ Name = 'VS Code Insiders'; Dir = '.vscode-insiders'; App = 'Code - Insiders' },
    @{ Name = 'Cursor';           Dir = '.cursor';          App = 'Cursor' },
    @{ Name = 'Windsurf';         Dir = '.windsurf';        App = 'Windsurf' },
    @{ Name = 'VSCodium';         Dir = '.vscode-oss';      App = 'VSCodium' },
    @{ Name = 'Trae';             Dir = '.trae';            App = 'Trae' },
    @{ Name = 'Kiro';             Dir = '.kiro';            App = 'Kiro' }
)

function Get-LatestMaterial([string]$extDir) {
    if (-not (Test-Path -LiteralPath $extDir)) { return $null }
    $dirs = Get-ChildItem -LiteralPath $extDir -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "$ExtId-*" }
    if (-not $dirs) { return $null }
    $best = $dirs | Sort-Object -Descending -Property @{ Expression = {
        $v = [regex]::Match($_.Name, '\d+(\.\d+){1,3}').Value
        try { [version]$v } catch { [version]'0.0' } } } | Select-Object -First 1
    return $best.FullName
}

$UserHome = $env:USERPROFILE
if (-not $UserHome) { $UserHome = [Environment]::GetFolderPath('UserProfile') }
$AppData = $env:APPDATA
if (-not $AppData) { $AppData = Join-Path $UserHome 'AppData\Roaming' }

$Targets = New-Object System.Collections.Generic.List[object]
function Add-Target($name, $ext, $settings) {
    foreach ($t in $Targets) { if ($t.Ext -eq $ext) { return } }
    $Targets.Add([pscustomobject]@{ Name = $name; Ext = $ext; Material = (Get-LatestMaterial $ext); Settings = $settings })
}

Write-Host ''
Info "正在搜索已安装的 Material Icon Theme（$ExtId）……"

if ($ExtensionsDir) {
    if (-not (Test-Path -LiteralPath $ExtensionsDir)) { Fail "指定的扩展目录不存在：$ExtensionsDir" }
    if (-not $SettingsPath) { Fail '使用 -ExtensionsDir 时必须同时指定 -SettingsPath' }
    Add-Target '手动指定' (Resolve-Path -LiteralPath $ExtensionsDir).Path $SettingsPath
} else {
    foreach ($e in $Editors) {
        $ext = Join-Path (Join-Path $UserHome $e.Dir) 'extensions'
        if (Get-LatestMaterial $ext) {
            Add-Target $e.Name $ext (Join-Path $AppData "$($e.App)\User\settings.json")
        }
    }
    # 便携版 VS Code（环境变量 VSCODE_PORTABLE）
    if ($env:VSCODE_PORTABLE) {
        $ext = Join-Path $env:VSCODE_PORTABLE 'extensions'
        if (Get-LatestMaterial $ext) { Add-Target 'VS Code（便携版）' $ext (Join-Path $env:VSCODE_PORTABLE 'user-data\User\settings.json') }
    }
    # 兜底：用户目录下任意 .xxx\extensions 中装有该插件（未知/新编辑器）
    Get-ChildItem -LiteralPath $UserHome -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name.StartsWith('.') } | ForEach-Object {
            $ext = Join-Path $_.FullName 'extensions'
            if ((Get-LatestMaterial $ext) -and -not ($Targets | Where-Object { $_.Ext -eq $ext })) {
                Add-Target "未知编辑器（$($_.Name)）" $ext $null
            }
        }
}

if ($Targets.Count -eq 0) {
    Warn '没有在任何编辑器中找到 Material Icon Theme 官方插件。'
    Write-Host '      请先在编辑器扩展市场搜索 "Material Icon Theme"（作者 Philipp Kief）并安装，然后重新运行本脚本。'
    Write-Host '      如果编辑器安装在非常规位置，可手动指定：'
    Write-Host '        .\install.ps1 -ExtensionsDir <扩展目录> -SettingsPath <settings.json 路径>'
    if (-not $Yes -and (Confirm-Step '是否现在手动输入扩展目录？')) {
        $e = (Read-Host "扩展目录（包含 $ExtId-* 的文件夹）").Trim('"', ' ')
        $s = (Read-Host 'settings.json 完整路径').Trim('"', ' ')
        if (-not (Test-Path -LiteralPath $e)) { Fail "目录不存在：$e" }
        if (-not (Get-LatestMaterial $e)) { Warn "该目录下没有找到 $ExtId-*，仍将继续。" }
        Add-Target '手动指定' $e $s
    } else { exit 1 }
}

foreach ($t in $Targets) {
    if (-not $t.Settings) {
        if ($Yes) { $t.Settings = '__SKIP__' }
        else {
            Warn "$($t.Name) 的 settings.json 位置未知（扩展目录：$($t.Ext)）"
            $s = (Read-Host '  请输入其 settings.json 完整路径（直接回车跳过此项）').Trim('"', ' ')
            if ($s) { $t.Settings = $s } else { $t.Settings = '__SKIP__' }
        }
    }
}

# ---------------------------------------------------------------- 打印
Write-Host ''
Ok "共检测到 $($Targets.Count) 处安装："
for ($i = 0; $i -lt $Targets.Count; $i++) {
    $t = $Targets[$i]
    Write-Host "  [$($i + 1)] $($t.Name)"
    if ($t.Material) {
        Write-Host "      官方插件：$(Split-Path -Leaf $t.Material)"
        if (-not (Test-Path -LiteralPath (Join-Path $t.Material 'dist\material-icons.json'))) {
            Write-Host '      注意：未找到 dist\material-icons.json，插件版本可能过旧或结构不同' -ForegroundColor Yellow
        }
    }
    Write-Host "      图标安装到：$(Join-Path $t.Ext $IconDirName)\"
    if ($t.Settings -eq '__SKIP__') { Write-Host '      settings：跳过此项' -ForegroundColor Yellow }
    elseif (Test-Path -LiteralPath $t.Settings) { Write-Host "      settings：$($t.Settings)" }
    else { Write-Host "      settings：$($t.Settings)（不存在，将新建）" -ForegroundColor Yellow }
}
Write-Host ''

# ---------------------------------------------------------------- 选择
$Selected = @()
if ($Targets.Count -eq 1 -or $Yes) { $Selected = 0..($Targets.Count - 1) }
else {
    $sel = (Read-Host '请选择要安装的编号（如 1 或 1,3；回车或 a = 全部；q = 退出）') -replace '\s', ''
    if ($sel -match '^[qQ]$') { Info '已取消。'; exit 0 }
    if (-not $sel -or $sel -match '^[aA]$') { $Selected = 0..($Targets.Count - 1) }
    else {
        foreach ($p in $sel.Split(',')) {
            $n = 0
            if (-not [int]::TryParse($p, [ref]$n) -or $n -lt 1 -or $n -gt $Targets.Count) { Fail "无效编号：$p" }
            $Selected += ($n - 1)
        }
    }
}
$Selected = @($Selected | Sort-Object -Unique | Where-Object { $Targets[$_].Settings -ne '__SKIP__' })
if ($Selected.Count -eq 0) { Fail '没有可安装的目标。' }

Write-Host '将要安装到：'
foreach ($i in $Selected) { Write-Host "  - $($Targets[$i].Name)" }
if (-not (Confirm-Step '确认安装？')) { Info '已取消，未做任何修改。'; exit 0 }

# ---------------------------------------------------------------- 图标来源
function Test-Source($d) {
    return ($d -and (Test-Path -LiteralPath (Join-Path $d 'icons')) -and (Test-Path -LiteralPath (Join-Path $d 'associations.json')))
}
$Tmp = $null
try {
    if ($Source) {
        if (-not (Test-Source $Source)) { Fail "-Source 目录缺少 icons\ 或 associations.json：$Source" }
    } elseif ($PSScriptRoot -and (Test-Source $PSScriptRoot)) {
        $Source = $PSScriptRoot
        Info "使用本地仓库：$Source"
    } else {
        $Tmp = Join-Path ([IO.Path]::GetTempPath()) ("mci-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $Tmp | Out-Null
        $kind = 'heads'; if ($Ref -like 'v*') { $kind = 'tags' }
        $url = "https://github.com/$Repo/archive/refs/$kind/$Ref.zip"
        Info "正在从 GitHub 下载图标包：$url"
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
        $zip = Join-Path $Tmp 'src.zip'
        $ok = $false
        for ($try = 1; $try -le 3 -and -not $ok; $try++) {
            try { Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing; $ok = $true }
            catch { Warn "第 $try 次下载失败：$($_.Exception.Message)"; Start-Sleep -Seconds 2 }
        }
        if (-not $ok) { Fail '下载失败，请检查网络/代理后重试；或手动下载仓库 ZIP 解压后运行其中的 install.cmd。' }
        Expand-Archive -LiteralPath $zip -DestinationPath $Tmp -Force
        $Source = (Get-ChildItem -LiteralPath $Tmp -Directory | Select-Object -First 1).FullName
        if (-not (Test-Source $Source)) { Fail '下载的压缩包结构不正确。' }
    }

    $svgs = @(Get-ChildItem -LiteralPath (Join-Path $Source 'icons') -Filter '*.svg' -File)
    if ($svgs.Count -eq 0) { Fail "图标来源中没有 SVG 文件：$Source\icons" }
    $assocText = [System.IO.File]::ReadAllText((Join-Path $Source 'associations.json'), [System.Text.Encoding]::UTF8)
    $top = Get-Pairs (ConvertFrom-Jsonc $assocText)
    $Managed = @{ folders = $null; files = $null }
    foreach ($p in $top) { if ($p[0] -eq 'folders' -or $p[0] -eq 'files') { $Managed[$p[0]] = Get-Pairs $p[1] } }
    if (-not $Managed.folders -and -not $Managed.files) { $Managed.folders = $top }   # 旧格式：只有文件夹映射
    $need = New-Object System.Collections.Generic.List[string]
    if ($Managed.folders) { foreach ($p in $Managed.folders) { $need.Add([string]$p[1]); $need.Add("$($p[1])-open") } }  # 文件夹需关闭/展开两种状态
    if ($Managed.files) { foreach ($p in $Managed.files) { $need.Add([string]$p[1]) } }
    $missing = @()
    foreach ($n in ($need | Sort-Object -Unique)) {
        if (-not (Test-Path -LiteralPath (Join-Path $Source "icons\$n.svg"))) { $missing += $n }
    }
    if ($missing.Count) { Fail "图标包缺少以下 SVG：$($missing -join ', ')" }

    # ------------------------------------------------------------ 安装
    $failed = $false
    foreach ($i in $Selected) {
        $t = $Targets[$i]
        Write-Host ''
        Info "安装到 $($t.Name) ……"
        $dest = Join-Path $t.Ext $IconDirName
        try {
            if (-not (Test-Path -LiteralPath $dest)) { New-Item -ItemType Directory -Path $dest -Force | Out-Null }
            Get-ChildItem -LiteralPath $dest -Filter '*.svg' -File -ErrorAction SilentlyContinue | Remove-Item -Force
            foreach ($f in $svgs) { Copy-Item -LiteralPath $f.FullName -Destination $dest -Force }
            Ok "已复制 $($svgs.Count) 个 SVG -> $dest"
        } catch {
            Warn "复制图标失败（可能是权限问题或文件被占用）：$($_.Exception.Message)"; $failed = $true; continue
        }
        if (-not (Merge-Settings $t.Settings $Managed)) { $failed = $true; continue }
        $st = [System.IO.File]::ReadAllText($t.Settings, [System.Text.Encoding]::UTF8)
        if ($st -notmatch '"workbench\.iconTheme"\s*:\s*"material-icon-theme"') {
            Warn '该编辑器当前的文件图标主题不是 Material Icon Theme。'
            Write-Host '      请在命令面板执行 "Preferences: File Icon Theme"，选择 "Material Icon Theme"。'
        }
    }
} finally {
    if ($Tmp -and (Test-Path -LiteralPath $Tmp)) { Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host ''
if (-not $failed) {
    Ok '全部完成！请在编辑器中按 Ctrl+Shift+P 执行 "Developer: Reload Window" 使图标生效。'
} else {
    Warn '部分目标安装失败，请查看上方信息。'
    exit 1
}
