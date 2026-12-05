@echo off
setlocal EnableExtensions
rem Folia (Windows desktop) - fix for the built-in Qishui music source reporting "no audio returned".
rem the work is done by the PowerShell part embedded below. See there for usage.
set "FOLIA_PATCH_SELF=%~f0"
set "FOLIA_PATCH_TMP=%TEMP%\folia-qishui-fix-%RANDOM%%RANDOM%.ps1"
set "FOLIA_PATCH_CLICK="
rem When started by double-click, keep the window open at the end so the result can be read.
echo %cmdcmdline% | find /i "%~nx0" >nul 2>&1 && set "FOLIA_PATCH_CLICK=1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:FOLIA_PATCH_SELF,[Text.Encoding]::UTF8); $m='# ==== PowerShell' + ' part ===='; $i=$t.IndexOf($m); if($i -lt 0){exit 9}; [IO.File]::WriteAllText($env:FOLIA_PATCH_TMP,$t.Substring($i),(New-Object Text.UTF8Encoding($true)))"
if not exist "%FOLIA_PATCH_TMP%" (
    echo [ERROR] The PowerShell part of this script could not be started. Is this file complete?
    if defined FOLIA_PATCH_CLICK pause
    exit /b 9
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%FOLIA_PATCH_TMP%" %*
set "FOLIA_PATCH_RC=%ERRORLEVEL%"
del /f /q "%FOLIA_PATCH_TMP%" >nul 2>&1
if defined FOLIA_PATCH_CLICK pause
exit /b %FOLIA_PATCH_RC%

# ==== PowerShell part ====
# Folia for Windows, built-in Qishui (汽水音乐) source: playback fix. The batch header above only starts this part.
#
# Why: since about 2026-12 the Qishui car service answers /media/mget/ (the by-id track record) without
# `player_info`, the part that carries the play address. Folia's `audio` operation then fails with
# "Qishui returned no player information" and the player shows "汽水未返回音频". /search/ still returns
# `player_info` for the same track id. The patch adds one step to the mod's main bundle
# (resources\builtin-mods\qishui\index.cjs): when the by-id record has no player_info, it is completed
# from a search by the record's own name and artists. Nothing else in the bundle is touched.
#
#   folia-qishui-fix.bat                  find the Folia installation, then patch it
#   folia-qishui-fix.bat "D:\Apps\Folia"  patch that installation (its folder, Folia.exe or index.cjs)
#   folia-qishui-fix.bat -Check           report only; change nothing
#   folia-qishui-fix.bat -Restore         put the original index.cjs back
#   options:  -Yes  answer every question with yes    -NoRestart  never close or start Folia
#
# Exit codes: 0 done or nothing to do, 1 error, 2 Folia not found, 3 file does not match the patch, 4 declined.

$ErrorActionPreference = 'Stop'

$KnownOriginal = '17a87dfe08ebaa85b650b5260c648b037283d9950f70ed18960c7276826d2f3c'  # index.cjs as shipped in Folia 0.8.2
$KnownVersion  = '0.8.2'
$RelTarget     = 'resources\builtin-mods\qishui\index.cjs'
$BackupName    = 'index.cjs.qishui-fix.orig'
$Marker        = 'async withPlayer(id) {'
$ScriptName    = [IO.Path]::GetFileName($env:FOLIA_PATCH_SELF)
if (-not $ScriptName) { $ScriptName = 'folia-qishui-fix.bat' }

# The JavaScript to insert. Leading ">" characters of a line stand for tabs, so the block stays the same
# after being pasted through editors that turn tabs into spaces; the rest of each line is inserted as written.
$cacheTemplate = @'
// player_info recovered from search per track id, for the account it was asked for (see createCatalog.withPlayer).
const recoveredPlayers = /* @__PURE__ */ new Map();
'@
$methodTemplate = @'
>>>// 2026-12: the service stopped attaching player_info to /media/mget/ records (they say require_login, and
>>>// account credentials are refused there with 28001003), while /search/ still carries it for the same track
>>>// id. A record without it is completed from a search by the record's own name and artists; what the search
>>>// gives (the whole song, or a preview clip of a member-only track) is what resolveAudio reads as before.
>>>async withPlayer(id) {
>>>>const entity = await this.track(id);
>>>>if (entity.player_info) return entity;
>>>>const user = sessions?.get?.()?.userId || null;
>>>>const cached = recoveredPlayers.get(id);
>>>>if (cached && cached.user === user && cached.until > Date.now()) return { ...entity, player_info: cached.player };
>>>>const base = entity.base_info || {};
>>>>const names = [...(entity.related_info?.artist_links || []), ...(base.song_maker_team?.composers || [])].map((artist) => artist?.name).filter(Boolean);
>>>>const queries = [...new Set([[base.name, ...new Set(names)].filter(Boolean).join(" "), base.name].filter(Boolean))];
>>>>for (const query of queries) {
>>>>>const searchId = require("node:crypto").randomUUID();
>>>>>let cursor = "0";
>>>>>for (let page = 0; page < 3; page++) {
>>>>>>const data = await platform("/search/", {
>>>>>>>q: query,
>>>>>>>cursor,
>>>>>>>search_id: searchId,
>>>>>>>from_search_id: searchId,
>>>>>>>search_method: "input",
>>>>>>>search_type: "track",
>>>>>>>search_scene: "normal",
>>>>>>>scene_name: "search",
>>>>>>>ab_param: "",
>>>>>>>last_viewed_media: {}
>>>>>>});
>>>>>>const groups = Array.isArray(data.result_groups) ? data.result_groups : [];
>>>>>>const group = groups.find((value) => value.id === "tracks") || groups[0];
>>>>>>for (const row of group?.data || []) {
>>>>>>>const track = row?.entity?.track;
>>>>>>>if (!track?.player_info || String(track.base_info?.id || track.id) !== id) continue;
>>>>>>>const expires = Object.values(track.player_info).map((variant) => Number(variant?.video_model_info?.expire_at) * 1000).filter((value) => value > Date.now());
>>>>>>>recoveredPlayers.delete(id);
>>>>>>>recoveredPlayers.set(id, { user, player: track.player_info, until: Math.min(Date.now() + 1800000, expires.length ? Math.min(...expires) : Infinity) });
>>>>>>>while (recoveredPlayers.size > 500) recoveredPlayers.delete(recoveredPlayers.keys().next().value);
>>>>>>>console.info("[Qishui] /media/mget/ gave no player_info; recovered it from search");
>>>>>>>return { ...entity, player_info: track.player_info };
>>>>>>}
>>>>>>const next = Number(group?.next_cursor);
>>>>>>if (!group || group.has_more !== true || !Number.isSafeInteger(next) || next <= Number(cursor)) break;
>>>>>>cursor = String(next);
>>>>>}
>>>>}
>>>},
>>>
'@

$anchorCall    = 'data = await resolveAudio(client, await catalog.track(p.id), raw.quality);'
$anchorCallNew = 'data = await resolveAudio(client, await catalog.withPlayer(p.id), raw.quality);'
$anchorFactory = 'function createCatalog({ platform, sessions }, { now } = {}) {'
$anchorNext    = "`t`t`tasync playlist_tracks({ id, ownerId, limit, offset }) {"

function Say([string]$Text, [string]$Color) {
    if ($Color) { Write-Host $Text -ForegroundColor $Color } else { Write-Host $Text }
}
function Ask([string]$Question) {
    if ($script:AssumeYes) { return $true }
    $answer = Read-Host "$Question [Y/n]"
    return ([string]::IsNullOrWhiteSpace($answer) -or $answer -match '^(y|yes)$')
}
function Count-Text([string]$Text, [string]$Needle) {
    $count = 0; $at = 0
    while (($at = $Text.IndexOf($Needle, $at, [StringComparison]::Ordinal)) -ge 0) { $count++; $at += $Needle.Length }
    return $count
}
function Hash-File([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Short([string]$Hash) { if ($Hash) { return $Hash.Substring(0, 12) } else { return '------------' } }
function Convert-Template([string]$Text, [string]$NewLine) {
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($line in ($Text.Replace("`r`n", "`n").Split("`n"))) {
        $line = $line.TrimEnd()
        $tabs = [regex]::Match($line, '^>+')
        if ($tabs.Success) { $line = ("`t" * $tabs.Length) + $line.Substring($tabs.Length) }
        $lines.Add($line)
    }
    return [string]::Join($NewLine, $lines)
}

function Get-InstallInfo([string]$Dir) {
    $exe = Join-Path $Dir 'Folia.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { $exe = $null }
    $version = '未知'
    if ($exe) {
        try { $v = (Get-Item -LiteralPath $exe).VersionInfo.ProductVersion; if ($v) { $version = ($v -replace '^(\d+\.\d+\.\d+)\.0$', '$1') } } catch {}
    }
    return @{ Dir = $Dir; Exe = $exe; Target = (Join-Path $Dir $RelTarget); Version = $version }
}

# Accepts the Folia folder, Folia.exe, the resources folder, builtin-mods, the qishui folder or index.cjs itself.
function Resolve-Install([string]$P) {
    if (-not (Test-Path -LiteralPath $P)) { return $null }
    $item = Get-Item -LiteralPath $P -Force
    $target = $null
    if ($item.PSIsContainer) {
        foreach ($rel in @($RelTarget, 'builtin-mods\qishui\index.cjs', 'qishui\index.cjs', 'index.cjs')) {
            $candidate = Join-Path $item.FullName $rel
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $target = $candidate; break }
        }
        if (-not $target) { return $null }
    } else {
        if ($item.Name -ieq 'index.cjs') { $target = $item.FullName }
        else {
            $target = Join-Path $item.DirectoryName $RelTarget
            if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { return $null }
        }
    }
    $dir = Split-Path -Parent $target
    for ($i = 0; $i -lt 3; $i++) {
        $parent = Split-Path -Parent $dir
        if (-not $parent -or $parent -eq $dir) { break }
        $dir = $parent
        if (Test-Path -LiteralPath (Join-Path $dir 'Folia.exe') -PathType Leaf) { break }
    }
    $info = Get-InstallInfo $dir
    $info.Target = $target
    return $info
}

# Every installation that carries the Qishui mod: the uninstall registry, a running Folia, the default folders.
function Find-Installs {
    $found = @{}
    $candidates = New-Object System.Collections.Generic.List[string]
    foreach ($root in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
                        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
                        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $entry = $null
            try { $entry = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction Stop } catch { continue }
            if (-not $entry -or -not ($entry.DisplayName -match '^Folia(\s|$)')) { continue }
            foreach ($value in @($entry.InstallLocation, $entry.DisplayIcon, $entry.UninstallString)) {
                if ($value) { $candidates.Add([string]$value) }
            }
        }
    }
    foreach ($proc in @(Get-Process -Name Folia -ErrorAction SilentlyContinue)) {
        $path = $null
        try { $path = $proc.Path } catch {}
        if ($path) { $candidates.Add($path) }
    }
    foreach ($folder in @((Join-Path $env:LOCALAPPDATA 'Programs\Folia'), (Join-Path $env:LOCALAPPDATA 'Programs\folia-major'),
                          (Join-Path $env:ProgramFiles 'Folia'), (Join-Path $env:ProgramFiles 'folia-major'))) {
        if ($folder) { $candidates.Add($folder) }
    }
    if (${env:ProgramFiles(x86)}) {
        $candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'Folia'))
        $candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'folia-major'))
    }
    foreach ($candidate in $candidates) {
        $s = ([string]$candidate).Trim()
        if ($s.StartsWith('"')) {
            $end = $s.IndexOf('"', 1)
            if ($end -gt 0) { $s = $s.Substring(1, $end - 1) }
        } else {
            $s = ($s -split '\s+')[0]
        }
        $s = $s -replace ',\s*-?\d+$', ''
        if (-not $s) { continue }
        if (Test-Path -LiteralPath $s -PathType Container) { $dir = $s }
        else { $dir = Split-Path -Parent $s }
        if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
        $target = Join-Path $dir $RelTarget
        if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { continue }
        $found[$dir.ToLowerInvariant()] = $dir
    }
    return @($found.Values | Sort-Object)
}

# The state of index.cjs: missing, patched, original (the patch fits), or foreign (the patch does not fit).
function Get-State([string]$Target) {
    if (-not (Test-Path -LiteralPath $Target -PathType Leaf)) { return 'missing' }
    $text = [IO.File]::ReadAllText($Target, [Text.Encoding]::UTF8)
    if ($text.Contains($Marker) -and $text.Contains('catalog.withPlayer(p.id)')) { return 'patched' }
    if (-not $text.Contains('Qishui returned no player information')) { return 'foreign' }
    foreach ($needle in @($anchorCall, $anchorFactory, $anchorNext)) {
        if ((Count-Text $text $needle) -ne 1) { return 'foreign' }
    }
    return 'original'
}

function Apply-Patch([string]$Target, [string]$Backup) {
    $text = [IO.File]::ReadAllText($Target, [Text.Encoding]::UTF8)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $method = Convert-Template $methodTemplate $nl
    $cache  = Convert-Template $cacheTemplate $nl
    $new = $text.Replace($anchorCall, $anchorCallNew)
    $new = $new.Replace($anchorFactory, $cache + $nl + $anchorFactory)
    $new = $new.Replace($anchorNext, $method + $anchorNext)
    if ($new -eq $text) { throw '补丁没有产生任何改动，文件未被修改。' }

    $original = Hash-File $Target
    Copy-Item -LiteralPath $Target -Destination $Backup -Force
    if ((Hash-File $Backup) -ne $original) { throw '备份文件校验失败，原文件未被修改。' }
    Say ("  1/3 备份原文件  {0}  （sha256 {1}）" -f $Backup, (Short $original))

    $utf8 = New-Object Text.UTF8Encoding($false)
    $sha = [Security.Cryptography.SHA256]::Create()
    $expected = ([BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($new)))).Replace('-', '').ToLowerInvariant()
    $written = $false
    for ($attempt = 1; $attempt -le 3 -and -not $written; $attempt++) {
        try { [IO.File]::WriteAllText($Target, $new, $utf8); $written = $true }
        catch {
            if ($attempt -eq 3) {
                if ($_.Exception.Message -match '拒绝访问|denied|权限') { throw '没有权限写入这个文件。请右键本脚本，选择「以管理员身份运行」。' }
                throw
            }
            Start-Sleep -Seconds 1
        }
    }
    Say ("  2/3 写入补丁    {0} → {1} 字节" -f $text.Length, $new.Length)

    $actual = Hash-File $Target
    if ($actual -ne $expected) {
        Copy-Item -LiteralPath $Backup -Destination $Target -Force
        throw ("写入后校验失败，已自动换回原文件。（期望 {0}，实际 {1}）" -f (Short $expected), (Short $actual))
    }
    Say ("  3/3 校验        sha256 {0}，新增代码已在文件中" -f (Short $actual))
}

function Get-FoliaProcesses([string]$Exe) {
    $result = New-Object System.Collections.Generic.List[System.Diagnostics.Process]
    foreach ($proc in @(Get-Process -Name Folia -ErrorAction SilentlyContinue)) {
        $path = $null
        try { $path = $proc.Path } catch {}
        if ($path -and $path.Equals($Exe, [StringComparison]::OrdinalIgnoreCase)) { $result.Add($proc) }
    }
    return $result
}

# ---- arguments ---------------------------------------------------------------------------------------
$mode = 'patch'; $userPath = $null; $assumeYes = $false; $noRestart = $false
foreach ($arg in @($args)) {
    $a = [string]$arg
    if ($a -match '^[-]+(help|h)$') { $mode = 'help' }
    elseif ($a -match '^[-]+(restore|undo)$') { $mode = 'restore' }
    elseif ($a -match '^[-]+(check|dry-run|dryrun|status)$') { $mode = 'check' }
    elseif ($a -match '^[-]+(yes|y)$') { $assumeYes = $true }
    elseif ($a -match '^[-]+(no-restart|norestart)$') { $noRestart = $true }
    elseif ($a -match '^-') { Say "未知的选项：$a（用 -Help 查看用法）" 'Yellow' }
    else { $userPath = $a }
}
$script:AssumeYes = $assumeYes

try {
    if ($mode -eq 'help') {
        Say ''
        Say "用法：$ScriptName [Folia 路径] [选项]" 'Cyan'
        Say ''
        Say '  不带参数             自动查找 Folia 并打补丁'
        Say '  "D:\Apps\Folia"      给指定安装打补丁（可以拖动 Folia 文件夹或 Folia.exe 到本脚本上）'
        Say '  -Check              只检查、只报告，不改任何文件'
        Say '  -Restore            还原成原版 index.cjs'
        Say '  -Yes                所有询问都回答“是”    -NoRestart  不关闭、不启动 Folia'
        Say ''
        Say '退出码：0 完成或无需处理  1 出错  2 没找到 Folia  3 文件和补丁对不上  4 你选择了取消'
        exit 0
    }

    Say ''
    Say 'Folia 汽水音乐「未返回音频」修复补丁（Windows 桌面版）' 'Cyan'
    Say ''

    # ---- locate --------------------------------------------------------------------------------------
    $install = $null
    if ($userPath) {
        $install = Resolve-Install $userPath
        if (-not $install) {
            Say "这个路径里找不到汽水音源模组：$userPath" 'Red'
            Say '请给出 Folia 的安装文件夹（里面有 Folia.exe）。本补丁需要带「音源模组」的 Folia 0.8.x 桌面版。'
            exit 2
        }
    } else {
        $installs = @(Find-Installs)
        if ($installs.Count -eq 0) {
            Say '没有自动找到 Folia。' 'Red'
            Say '把 Folia 的安装文件夹拖到本脚本图标上再运行，或者在命令行里写：'
            Say "  $ScriptName `"D:\你的\Folia`""
            Say "（文件夹里有 Folia.exe；本补丁需要带「音源模组」的 Folia 0.8.x Windows 桌面版）"
            exit 2
        }
        if ($installs.Count -eq 1) {
            $install = Get-InstallInfo $installs[0]
        } else {
            Say '找到了多个 Folia，请选择要打补丁的那个：' 'Yellow'
            for ($i = 0; $i -lt $installs.Count; $i++) { Say ("  {0}. {1}" -f ($i + 1), $installs[$i]) }
            $pick = 1
            if (-not $assumeYes) {
                $answer = Read-Host '输入序号（直接回车选 1）'
                $number = 0
                if ([int]::TryParse($answer, [ref]$number) -and $number -ge 1 -and $number -le $installs.Count) { $pick = $number }
            }
            $install = Get-InstallInfo $installs[$pick - 1]
        }
    }

    $target = $install.Target
    $backup = Join-Path (Split-Path -Parent $target) $BackupName
    Say ("Folia：  {0}（版本 {1}）" -f $install.Dir, $install.Version)
    Say ("目标：  {0}" -f $target)

    # ---- state ---------------------------------------------------------------------------------------
    $state = Get-State $target
    $hash = $null
    if ($state -ne 'missing') { $hash = Hash-File $target }
    switch ($state) {
        'missing' {
            Say '找不到 resources\builtin-mods\qishui\index.cjs。' 'Red'
            Say '本补丁需要带「音源模组」的 Folia 0.8.x 桌面版；更老的版本把汽水写在 app.asar 里，不适用。'
            exit 2
        }
        'foreign' {
            Say ("文件和补丁对不上（sha256 {0}）。" -f (Short $hash)) 'Red'
            Say '这个版本的汽水模组结构不同：官方新版本可能已经修复，或者代码被改过。'
            Say '先直接试播；仍然「未返回音频」的话，把 Folia 版本号告诉补丁作者。本脚本没有改动任何文件。'
            exit 3
        }
        'patched' {
            if ($mode -eq 'restore') {
                Say ("状态：  已打过补丁（sha256 {0}）。" -f (Short $hash))
            } else {
                Say ("状态：  已经打过补丁（sha256 {0}），不需要重复操作。" -f (Short $hash)) 'Green'
                if ($install.Exe -and @(Get-FoliaProcesses $install.Exe).Count -gt 0) {
                    Say 'Folia 正在运行。如果打完补丁后还没有重启过它，请完全退出（托盘图标右键 → 退出）再打开。' 'Yellow'
                }
                exit 0
            }
        }
        default {
            if ($hash -eq $KnownOriginal) {
                Say ("状态：  原版文件，Folia $KnownVersion（这个版本的补丁效果已经验证过）。" ) 'Green'
            } else {
                Say ("状态：  原版文件，但和已验证的 $KnownVersion 原版不完全相同（sha256 {0}）。" -f (Short $hash)) 'Yellow'
                Say 'Folia 版本不同，或者文件被别的补丁改过。三个插入点都能对上，补丁可以应用。'
                if ($mode -eq 'patch' -and -not (Ask '仍然应用补丁？')) { Say '已取消，没有改动任何文件。'; exit 4 }
            }
        }
    }
    if ($mode -eq 'check') {
        Say '检查结果：可以打补丁。去掉 -Check 重新运行本脚本即可应用。' 'Green'
        exit 0
    }

    # ---- restore / patch -----------------------------------------------------------------------------
    if ($mode -eq 'restore') {
        if ($state -ne 'patched') {
            # Nothing to undo. A backup left from an earlier version must not be copied over a newer original.
            if (Test-Path -LiteralPath $backup -PathType Leaf) {
                Remove-Item -LiteralPath $backup -Force
                Say '当前就是原版文件，没有需要还原的地方；之前留下的旧备份已删除。' 'Green'
            } else {
                Say '当前就是原版文件，没有需要还原的地方。' 'Green'
            }
            exit 0
        }
        if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
            Say "找不到备份文件 $BackupName，无法自动还原。" 'Red'
            Say '重新安装同一版本的 Folia 可以得到原版文件。'
            exit 1
        }
        Copy-Item -LiteralPath $backup -Destination $target -Force
        if ((Hash-File $target) -ne (Hash-File $backup)) { throw '还原后校验失败，请重新安装 Folia 得到原版文件。' }
        Remove-Item -LiteralPath $backup -Force
        Say ("已还原为原版文件（sha256 {0}），备份文件已删除。" -f (Short (Hash-File $target))) 'Green'
        Say '重启 Folia 后生效。'
        exit 0
    }

    Say ''
    Say '开始打补丁：' 'Cyan'
    Apply-Patch $target $backup
    Say ''
    Say '补丁完成。重启 Folia 后播放汽水音乐：' 'Green'
    Say '  非会员歌曲  整首播放'
    Say '  会员歌曲    约 60 秒的试听片段（Folia 会显示试听提示）'
    Say ("还原：$ScriptName -Restore    Folia 升级会覆盖补丁，升级后重新运行本脚本即可")
    Say ''

    # ---- restart -------------------------------------------------------------------------------------
    $exe = $install.Exe
    $running = @()
    if ($exe) { $running = @(Get-FoliaProcesses $exe) }
    if ($noRestart) {
        Say '请完全退出 Folia（托盘图标右键 → 退出）再重新打开，补丁才会生效。'
    } elseif (-not $exe) {
        Say '下次启动 Folia 时补丁自动生效。'
    } elseif ($running.Count -eq 0) {
        Say 'Folia 现在没有运行，下次启动时补丁自动生效。'
    } elseif (Ask '需要重启 Folia 补丁才生效。现在自动重启？') {
        foreach ($proc in $running) { $null = $proc.CloseMainWindow() }
        $deadline = (Get-Date).AddSeconds(12)
        while ((Get-Date) -lt $deadline -and @(Get-FoliaProcesses $exe).Count -gt 0) { Start-Sleep -Milliseconds 500 }
        if (@(Get-FoliaProcesses $exe).Count -gt 0 -and (Ask 'Folia 窗口已关但进程还在（缩到了托盘）。强制结束后重新打开？')) {
            Get-FoliaProcesses $exe | Stop-Process -Force
            Start-Sleep -Seconds 1
        }
        if (@(Get-FoliaProcesses $exe).Count -eq 0) {
            Start-Process -FilePath $exe
            Say 'Folia 已重新启动，现在可以播放一首汽水音乐试试。' 'Green'
        } else {
            Say 'Folia 仍在运行，没有重新启动。请完全退出（托盘图标右键 → 退出）后再打开。' 'Yellow'
        }
    } else {
        Say '好的。请完全退出 Folia（托盘图标右键 → 退出）再重新打开。'
    }
    exit 0
}
catch {
    Say ''
    Say ("出错了：{0}" -f $_.Exception.Message) 'Red'
    Say '如果文件已经被改动，运行  -Restore  可以换回原版。'
    exit 1
}
