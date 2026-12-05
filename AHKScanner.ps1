# ================================================================
#  AHK SCANNER  -  made by @rifinire
#  READ-ONLY: creates, modifies and deletes nothing.
#  No .txt, no .csv, no logs. Everything stays in memory.
#
#  Run:  powershell -ExecutionPolicy Bypass -File .\AHKScanner.ps1
#  Recommended: Windows Terminal, 24-bit colour
#  Deliberately ASCII-only source: symbols are built with [char].
# ================================================================

$ErrorActionPreference = 'SilentlyContinue'
try { Add-Type -AssemblyName System.IO.Compression.FileSystem } catch { }

if ($Host.Name -ne 'ConsoleHost') {
    Write-Host 'Open a normal PowerShell or Windows Terminal window. Not ISE.'
    return
}

# ---------------------------------------------------------------
#  Stato
# ---------------------------------------------------------------
$script:Opt       = @{ SkipSys = $true; Sort = 'Date'; Preview = 20 }
$script:Results   = @()
$script:Stats     = $null
$script:Filter    = ''
$script:RiskOnly  = $false
$script:Frame     = New-Object System.Text.StringBuilder
$script:CW        = 120
$script:CH        = 30
$script:PromptRow = 1
$script:PromptCol = 1

# ---------------------------------------------------------------
#  Colours and symbols. Palette from TerminalMenu: bg #010101,
#  light to dark gradient text, violet accent
# ---------------------------------------------------------------
$CSI      = "$([char]27)["
$FG_RESET = "${CSI}39m"
$BG       = "${CSI}48;2;1;1;1m"
$ACC      = "${CSI}38;2;168;130;245m"
$WHITE    = "${CSI}38;2;231;231;234m"
$DIM      = "${CSI}38;2;96;99;110m"
$GOOD     = "${CSI}38;2;126;214;160m"
$WARN     = "${CSI}38;2;236;190;96m"
$BAD      = "${CSI}38;2;236;112;112m"
$SEL_BG   = "${CSI}48;2;38;24;56m"   # dark violet behind the selected row

$BOX_H  = [string][char]0x2500   # linea orizzontale
$BOX_TL = [string][char]0x250C
$BOX_TR = [string][char]0x2510
$BOX_BL = [string][char]0x2514
$ARROW  = [string][char]0x2192
$BLOCK  = [string][char]0x2588
$PTR    = [string][char]0x203A
$UP     = [string][char]0x2191
$DN     = [string][char]0x2193

$ArtRaw = @'
    ___     __  __    __ __     _____    ______    ___     _   __
   /   |   / / / /   / //_/    / ___/   / ____/   /   |   / | / /
  / /| |  / /_/ /   / ,<       \__ \   / /       / /| |  /  |/ /
 / ___ | / __  /   / /| |     ___/ /  / /___    / ___ | / /|  /
/_/  |_|/_/ /_/   /_/ |_|    /____/   \____/   /_/  |_|/_/ |_/
'@
$script:Art = $ArtRaw -split "`r?`n"

# ---------------------------------------------------------------
#  Helper grafici
# ---------------------------------------------------------------
function Grad([string]$s, [int]$x = 0, [int]$span = 100) {
    # Same gradient as TerminalMenu: 232,232,235 to 52,55,62
    $o = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $s.Length; $i++) {
        $ch = $s[$i]
        if ($ch -eq ' ') { [void]$o.Append(' '); continue }
        $t = ($x + $i) / $span
        if ($t -gt 1) { $t = 1 }
        $r = [int](232 - 180 * $t)
        $g = [int](232 - 177 * $t)
        $b = [int](235 - 173 * $t)
        [void]$o.Append("${CSI}38;2;${r};${g};${b}m").Append($ch)
    }
    [void]$o.Append($FG_RESET)
    $o.ToString()
}

function Put([int]$r, [int]$c, [string]$t = '') {
    [void]$script:Frame.Append("${CSI}${r};${c}H${t}${CSI}K")
}

function Put-Sel([int]$r, [int]$c, [string]$t = '') {
    # Selected row: violet background, light text, black background restored
    [void]$script:Frame.Append("${CSI}${r};${c}H${SEL_BG}${WHITE}${t}${FG_RESET}${CSI}K${BG}")
}

function Draw-Progress([int]$r, [int]$Done, [int]$Total, [string]$Label) {
    $w   = [Math]::Max(8, $script:CW - 4 - $Label.Length - 6)
    $pct = if ($Total -gt 0) { [Math]::Min(1.0, $Done / [double]$Total) } else { 0.0 }
    $n   = [int][Math]::Floor($pct * $w)
    $o   = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $w; $i++) {
        if ($i -lt $n) {
            $t = $i / [Math]::Max(1, $w - 1)
            $rr = [int](168 - 116 * $t)
            $gg = [int](130 - 75 * $t)
            $bb = [int](245 - 183 * $t)
            [void]$o.Append("${CSI}38;2;${rr};${gg};${bb}m${BLOCK}")
        } else {
            [void]$o.Append("${DIM}${BOX_H}")
        }
    }
    Put $r 4 ("${DIM}${Label} ${WHITE}" + ('{0,3}%' -f [int]($pct * 100)) + "${DIM}  ${o}${FG_RESET}")
}

function Show-Frame {
    [Console]::Write($script:Frame.ToString())
    [void]$script:Frame.Clear()
}

function Reset-Screen {
    [Console]::Write("${BG}${CSI}2J${CSI}H")
}

function Get-Dim {
    $script:CW = [Math]::Min([Math]::Max([Console]::WindowWidth, 80), 132)
    $script:CH = [Math]::Max([Console]::WindowHeight, 22)
}

function Fit([string]$s, [int]$n, [switch]$Tail, [switch]$Pad) {
    if ($null -eq $s) { $s = '' }
    if ($n -lt 4) { $n = 4 }
    if ($s.Length -gt $n) {
        if ($Tail) { $s = '...' + $s.Substring($s.Length - ($n - 3)) }
        else       { $s = $s.Substring(0, $n - 1) + '~' }
    }
    if ($Pad) { $s = $s.PadRight($n) }
    $s
}

function Fmt-Size([long]$b) {
    if ($b -lt 1024)    { return "$b B" }
    if ($b -lt 1048576) { return ('{0:N1} KB' -f ($b / 1KB)) }
    return ('{0:N2} MB' -f ($b / 1MB))
}

function Get-VerColor([string]$v) {
    if ($v -like 'v2*') { return $ACC }
    if ($v -like 'v1*') { return $WARN }
    return $DIM
}

function Get-VerText([string]$v) {
    switch ($v) {
        'v1'    { 'AutoHotkey v1, declared with #Requires' }
        'v2'    { 'AutoHotkey v2, declared with #Requires' }
        'v1?'   { 'probably v1, inferred from syntax' }
        'v2?'   { 'probably v2, inferred from syntax' }
        default { 'unknown' }
    }
}

function Draw-Header {
    Put 1 4 ((Grad 'made by ' 0 40) + "${ACC}@rifinire${FG_RESET}")
    Put 2 4 (Grad ($BOX_H * ($script:CW - 8)) 0 $script:CW)
}

function Draw-Footer([string]$Hints) {
    Put ($script:CH - 1) 4 ''
    Put $script:CH 4 ''
}

function Draw-Art {
    $ax = 6
    for ($i = 0; $i -lt $script:Art.Count; $i++) {
        Put (4 + $i) $ax (Grad $script:Art[$i] $ax $script:CW)
    }
}

function Draw-Menu($Items, [int]$Sel, [int]$Row) {
    $w = $script:CW - 8
    Put $Row 4 (Grad ($BOX_TL + ($BOX_H * ($w - 2)) + $BOX_TR) 4 $script:CW)
    $y = $Row + 1
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $it  = $Items[$i]
        $lab = ('[{0}]  {1}' -f $it.Key, $it.Label).PadRight(30)
        if ($i -eq $Sel) {
            Put-Sel $y 4 "${ACC}${PTR} ${WHITE}${lab}${ACC}$($it.Value)"
        } else {
            Put $y 4 ('  ' + (Grad $lab 6 $script:CW) + "${DIM}$($it.Value)${FG_RESET}")
        }
        $y++
    }
    $y++
    $txt = $BOX_BL + $BOX_H + ' select ' + $ARROW
    Put $y 4 (Grad $txt 4 $script:CW)
    $script:PromptRow = $y
    $script:PromptCol = 4 + $txt.Length + 1
}

# ---------------------------------------------------------------
#  Input
# ---------------------------------------------------------------
function Read-KeyBlink([int]$Row, [int]$Col) {
    # Waits for a key with a blinking violet cursor
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $on = $null
    while ($true) {
        if ([Console]::KeyAvailable) { return [Console]::ReadKey($true) }
        $want = (($sw.ElapsedMilliseconds % 1000) -lt 600)
        if ($want -ne $on) {
            $on = $want
            if ($on) { $c = "${ACC}${BLOCK}${FG_RESET}" } else { $c = ' ' }
            [Console]::Write("${CSI}${Row};${Col}H${c}")
        }
        Start-Sleep -Milliseconds 40
    }
}

function Read-Text([int]$Row, [string]$Label) {
    Put $Row 4 "${ACC}${Label}${FG_RESET} ${WHITE}"
    Show-Frame
    [Console]::CursorVisible = $true
    $s = [Console]::ReadLine()
    [Console]::CursorVisible = $false
    [Console]::Write($FG_RESET)
    if ($null -eq $s) { return '' }
    return $s.Trim().Trim('"')
}

function Show-Notice([string]$Text) {
    Put ($script:PromptRow + 2) 4 "${WARN}${Text}${FG_RESET}"
    Put ($script:PromptRow + 3) 4 "${DIM}press any key...${FG_RESET}"
    Show-Frame
    [void][Console]::ReadKey($true)
}

# ---------------------------------------------------------------
#  File analysis, read only
# ---------------------------------------------------------------
function Get-AhkHead([string]$Path) {
    # Full source read feeds both version detection and the heuristic scan
    try {
        $fs = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $sr = [IO.StreamReader]::new($fs, [Text.Encoding]::UTF8, $true)
        try { return $sr.ReadToEnd() } finally { $sr.Dispose(); $fs.Dispose() }
    } catch { return '' }
}

function Get-AhkVersionFromHead([string]$head) {
    if (-not $head) { return '?' }
    if ($head -match '(?im)^\s*#Requires\s+AutoHotkey\s+v?2') { return 'v2' }
    if ($head -match '(?im)^\s*#Requires\s+AutoHotkey\s+v?1') { return 'v1' }
    if ($head -match '(?im)^\s*#AutoHotkey\s+v?2') { return 'v2' }

    $v1 = 0; $v2 = 0
    if ($head -match '(?im)^\s*#NoEnv\b')                                    { $v1 += 2 }
    if ($head -match '(?im)^\s*(SetBatchLines|SetWorkingDir|SendMode|MsgBox|Send|Run|Sleep|Gui|IfWinExist|WinActivate)\s*,') { $v1 += 2 }
    if ($head -match '%\w+%')                                                { $v1 += 1 }
    if ($head -match '=>')                                                   { $v2 += 2 }
    if ($head -match '(?i)\b(MsgBox|Run|Send|Sleep|MouseMove|Hotkey)\(')     { $v2 += 2 }
    if ($head -match '(?i)\bGui\(')                                          { $v2 += 2 }
    if ($head -match '(?i)\.OnEvent\(')                                      { $v2 += 2 }

    if ($v2 -gt $v1) { return 'v2?' }
    if ($v1 -gt $v2) { return 'v1?' }
    return '?'
}

function Get-AhkVersion([string]$Path) {
    Get-AhkVersionFromHead (Get-AhkHead $Path)
}

$script:RiskRules = @(
    [PSCustomObject]@{ Tag = 'memory';    Score = 4; Strong = $true;  RE = '(?i)(ReadProcessMemory|WriteProcessMemory|OpenProcess|VirtualAllocEx|NtReadVirtualMemory|NtWriteVirtualMemory|CreateToolhelp32Snapshot|Process32First)' }
    [PSCustomObject]@{ Tag = 'hook';      Score = 4; Strong = $true;  RE = '(?i)(SetWindowsHookEx|WH_KEYBOARD_LL|WH_MOUSE_LL|LowLevelKeyboardProc|InstallHook)' }
    [PSCustomObject]@{ Tag = 'overlay';   Score = 4; Strong = $true;  RE = '(?i)(TransColor|WS_EX_TRANSPARENT|E0x20|SetWindowLong|UpdateLayeredWindow|Gui[^\r\n]*AlwaysOnTop)' }
    [PSCustomObject]@{ Tag = 'mousevent'; Score = 3; Strong = $true;  RE = '(?i)(auto.?clicker|mouse_?event|mouse_?down|mouse_?up|mouse_?move|mouse_?click|double_?click|right_?click|left_?click|mouse_?button|TrackMouseEvent|SendInput|SendEvent|SendPlay|GetCursorPos|MouseWheel|\bClick\b)' }
    [PSCustomObject]@{ Tag = 'vision';    Score = 3; Strong = $true;  RE = '(?i)(ImageSearch|PixelGetColor|PixelSearch|FindColor|Gdip_|GetWindowRect|GetClientRect)' }
    [PSCustomObject]@{ Tag = 'aimbot';    Score = 3; Strong = $true;  RE = '(?i)(aimbot|aim.?assist|trigger.?bot|wallhack|\besp\b|recoil|fov)' }
    [PSCustomObject]@{ Tag = 'selfdestruct'; Score = 5; Strong = $true; RE = '(?i)(self\s*destruct|selfdel|Destructing\.\.\.|btnDestruct_Click|Clear\s+Temp|Clear\s+Prefetch|prefetch_block|delete\s+file\s+on\s+exit|RegDelValue|reg\s+delete|UserAssist|RunMRU|MountedDevices)' }
    [PSCustomObject]@{ Tag = 'injection'; Score = 5; Strong = $true; RE = '(?i)(WriteProcessMemory|InjectionMethod|INJECTING\.\.\.|NtWriteVirtualMemory|NtMapViewOfSection|NtUnmapViewOfSection|NtGetContextThread|tAllocateVirtualMemory|injector\.cpp|Found\s+javaw\.exe|injecting\s+automatically|Architecture\s+mismatch\s+between\s+injector)' }
    [PSCustomObject]@{ Tag = 'clicker'; Score = 4; Strong = $true; RE = '(?i)(set\s+left_cps|set\s+right_cps|CpsMinValue|CpsMaxValue|sldMinCPS|sldRMinCPS|get_CpsMax|get_cps|set_cps|slider_cps|Average\s+Left\s+CPS|Average\s+Right\s+CPS|Clicks\s+per\s+second|Maximum\s+CPS|Minimum\s+CPS|Randomizes\s+Current\s+CPS|Undetectable\s+Server-Side|\bcps\b)' }
    [PSCustomObject]@{ Tag = 'mouseclicking'; Score = 3; Strong = $true; RE = '(?i)(mouse_?event|GetAsyncKeyState|GetAsyncKey|MouseEventHandler|MouseClickDelay|MOUSEEVENTF_LEFTDOWN|MOUSEEVENTF_RIGHTDOWN|MOUSEEVENTF_MOVE|TrackMouseEvent|Send\s+Input|Invoke-Click|X1\s+mouse|X2\s+mouse|MOUSE4|MOUSE5)' }
    [PSCustomObject]@{ Tag = 'autoclick'; Score = 3; Strong = $true;  RE = '(?i)(auto.?click|autoclicker|clicker|repeat[^\r\n]*click)' }
    [PSCustomObject]@{ Tag = 'hotkey';    Score = 2; Strong = $false; RE = '(?i)(^\s*[^\s;]+\s*::|#Hotkey|\bHotkey\s*,|\bhotkey\b)' }
    [PSCustomObject]@{ Tag = 'keys';      Score = 2; Strong = $false; RE = '(?i)\b(GetAsyncKeyState|GetKeyState|KeyWait|SendRaw|ControlSend|Send)\b' }
    [PSCustomObject]@{ Tag = 'process';   Score = 2; Strong = $false; RE = '(?i)(^\s*(Run|Process),\s|WinActivate|WinGet|ControlClick)' }
    [PSCustomObject]@{ Tag = 'timing';    Score = 1; Strong = $false; RE = '(?i)\b(delay|interval|sleep|cooldown|random\s+delay)\b|\bCPS\b|Clicks\s+Per\s+Second' }
    [PSCustomObject]@{ Tag = 'gui';       Score = 1; Strong = $false; RE = '(?i)\bgui\b' }
    [PSCustomObject]@{ Tag = 'sleep';     Score = 1; Strong = $false; RE = '(?i)\bsleep\b' }
    [PSCustomObject]@{ Tag = 'suspend';   Score = 1; Strong = $false; RE = '(?i)(#SuspendExempt|\bsuspend\b)' }
)

function Get-Risk([string]$head) {
    # Heuristic cheat detection, read only. No code is executed
    if (-not $head) { return @{ Score = 0; Tags = ''; Kind = 'empty' } }
    $magic = $head.Substring(0, [Math]::Min(4, $head.Length))
    if ($magic.StartsWith('MZ') -or $magic.StartsWith([string][char]0x7F + 'ELF') -or
        $head.IndexOf([char]0) -ge 0) {
        return @{ Score = 0; Tags = ''; Kind = 'binary' }
    }

    $score  = 0
    $strong = $false
    $tags   = New-Object System.Collections.Generic.List[string]
    foreach ($rule in $script:RiskRules) {
        if ($head -match $rule.RE) {
            $score += $rule.Score
            if ($rule.Strong) { $strong = $true }
            $tags.Add($rule.Tag)
        }
    }
    if (-not $strong -or $score -lt 5) { return @{ Score = 0; Tags = ''; Kind = 'script' } }
    return @{ Score = $score; Tags = ($tags -join ', '); Kind = 'script' }
}

function Add-PreviewLines($Reader, [int]$Lines, $Out) {
    while ($Out.Count -lt $Lines -and -not $Reader.EndOfStream) {
        $l = $Reader.ReadLine()
        if ($l.Length -gt 300) { $l = $l.Substring(0, 300) }
        $l = ($l -replace "`t", '    ') -replace '[\x00-\x1F\x7F]', ''   # strip control characters
        $Out.Add($l)
    }
}

function Get-Preview($it, [int]$Lines) {
    $out = New-Object System.Collections.Generic.List[string]
    if ($it.ZipPath) {
        try {
            $zip = [IO.Compression.ZipFile]::OpenRead($it.ZipPath)
            try {
                $e = $zip.GetEntry($it.Entry)
                if ($e) {
                    $sr = [IO.StreamReader]::new($e.Open(), [Text.Encoding]::UTF8, $true)
                    try { Add-PreviewLines $sr $Lines $out } finally { $sr.Dispose() }
                }
            } finally { $zip.Dispose() }
        } catch { }
        return $out
    }
    try {
        $fs = [IO.FileStream]::new($it.Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
        try { Add-PreviewLines $sr $Lines $out } finally { $sr.Dispose(); $fs.Dispose() }
    } catch { }
    $out
}

# ---------------------------------------------------------------
#  Scan, read only, ESC to cancel
# ---------------------------------------------------------------
function Get-TargetLabel {
    $roots = @(Get-Roots)
    if ($roots.Count -eq 0) { return 'no local drives' }
    if ($roots.Count -eq 1) { return $roots[0] }
    return '{0} local drives' -f $roots.Count
}

function Get-Roots {
    # Fixed and removable media that are ready. Skip CD/DVD and offline network drives.
    @([IO.DriveInfo]::GetDrives() |
        Where-Object { ($_.DriveType -eq 'Fixed' -or $_.DriveType -eq 'Removable') -and $_.IsReady } |
        ForEach-Object { $_.RootDirectory.FullName })
}

function Invoke-Scan([string[]]$Roots, [string]$Label) {
    Get-Dim
    Reset-Screen
    Draw-Header
    Put 4 4 ((Grad '[ Scanning ]' 4 $script:CW) + "${DIM}   $Label${FG_RESET}")
    Put 6 4 "${DIM}ESC = annulla${FG_RESET}"
    Draw-Footer 'scanning...'
    Show-Frame

    $skipNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $skipPaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($script:Opt.SkipSys) {
        foreach ($nm in '$Recycle.Bin', 'System Volume Information', 'node_modules', '$WinREAgent', '$Windows.~BT', 'Recovery', '.git') {
            [void]$skipNames.Add($nm)
        }
        foreach ($rt in $Roots) {
            $dr = [IO.Path]::GetPathRoot($rt)
            foreach ($pp in 'Windows', 'Windows.old', 'ProgramData\Microsoft', 'Program Files\WindowsApps') {
                [void]$skipPaths.Add((Join-Path $dr $pp))
            }
        }
    }

    $stack = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
    foreach ($rt in $Roots) {
        if (Test-Path -LiteralPath $rt -PathType Container) {
            $stack.Push([System.IO.DirectoryInfo]::new($rt))
        }
    }

    $found  = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    $dirs   = 0
    $cancel = $false
    $spin   = '|/-\'
    $si     = 0
    $sw     = [Diagnostics.Stopwatch]::StartNew()
    $last   = -1000

    while ($stack.Count -gt 0) {
        $d = $stack.Pop()
        $dirs++
        try {
            foreach ($f in $d.GetFiles('*.ahk')) {
                # Windows filter is loose, so check the exact extension again
                if ($f.Extension -ieq '.ahk') { $found.Add($f) }
            }
        } catch { }
        try {
            foreach ($s in $d.GetDirectories()) {
                if (([int]$s.Attributes -band 0x400) -ne 0) { continue }    # junction / symlink
                if ($skipNames.Contains($s.Name))    { continue }
                if ($skipPaths.Contains($s.FullName)) { continue }
                $stack.Push($s)
            }
        } catch { }

        if (($sw.ElapsedMilliseconds - $last) -ge 100) {
            $last = $sw.ElapsedMilliseconds
            $si++
            Put 8  4 ("${ACC}$($spin[$si % 4])${FG_RESET} " + (Grad 'scanning' 6 $script:CW))
            Put 10 4 ("${DIM}folders    ${WHITE}" + ('{0:N0}' -f $dirs) + $FG_RESET)
            Put 11 4 ("${DIM}found      ${ACC}$($found.Count)${FG_RESET}")
            Put 12 4 ("${DIM}time       ${WHITE}" + ('{0:N1}s' -f $sw.Elapsed.TotalSeconds) + $FG_RESET)
            Put 14 4 ("${DIM}" + (Fit $d.FullName ($script:CW - 10) -Tail) + $FG_RESET)
            Show-Frame
            if ([Console]::KeyAvailable) {
                $k = [Console]::ReadKey($true)
                if ($k.Key -eq 'Escape') { $cancel = $true; break }
            }
        }
    }

    # File analysis, full source read per file
    $list  = [System.Collections.Generic.List[object]]::new()
    $total = $found.Count
    $i     = 0
    foreach ($f in $found) {
        $i++
        if (($i % 10) -eq 0 -or $i -eq $total) {
            Draw-Progress 8 $i $total 'analisi'
            Put 9 4 "${DIM}$i / $total${FG_RESET}"
            Show-Frame
        }
        $head = Get-AhkHead $f.FullName
        $risk = Get-Risk $head
        $list.Add([PSCustomObject]@{
            Name     = $f.Name
            Path     = $f.FullName
            Dir      = $f.DirectoryName
            Modified = $f.LastWriteTime
            Created  = $f.CreationTime
            Accessed = $f.LastAccessTime
            Bytes    = [long]$f.Length
            Attr     = [string]$f.Attributes
            Ver      = (Get-AhkVersionFromHead $head)
            Kind     = [string]$risk.Kind
            Score    = [int]$risk.Score
            Risk     = [string]$risk.Tags
            Hash     = $null
        })
    }
    $script:Results = $list.ToArray()
    $script:Filter  = ''
    $script:RiskOnly = $false

    $res = $script:Results
    if ($res.Count -gt 0) {
        $dups = @($res | Group-Object { '{0}|{1}' -f $_.Name.ToLower(), $_.Bytes } | Where-Object { $_.Count -gt 1 }).Count
        $sum  = ($res | Measure-Object -Property Bytes -Sum).Sum
        $risk = @($res | Where-Object { $_.Score -ge 3 }).Count
    } else { $dups = 0; $sum = 0; $risk = 0 }

    $script:Stats = @{
        Total   = $res.Count
        V1      = @($res | Where-Object { $_.Ver -like 'v1*' }).Count
        V2      = @($res | Where-Object { $_.Ver -like 'v2*' }).Count
        Unk     = @($res | Where-Object { $_.Ver -notlike 'v1*' -and $_.Ver -notlike 'v2*' }).Count
        Bytes   = $sum
        Dups    = $dups
        Risk    = $risk
        Secs    = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        Label   = $Label
        Partial = $cancel
    }
}

function Start-Scan([string[]]$Roots, [string]$Label) {
    Invoke-Scan $Roots $Label
    if ($script:Results.Count -gt 0) {
        Show-Results
    } else {
        Reset-Screen
        Draw-Header
        Put 4 4 (Grad '[ Scanning ]' 4 $script:CW)
        Put 6 4 "${WARN}No .ahk files found, or scan cancelled.${FG_RESET}"
        Put 8 4 "${DIM}press any key...${FG_RESET}"
        Draw-Footer 'any key'
        Show-Frame
        [void][Console]::ReadKey($true)
    }
}

function Show-PathError([string]$Msg) {
    Put 10 4 "${BAD}${Msg}${FG_RESET}"
    Put 11 4 "${DIM}press any key...${FG_RESET}"
    Show-Frame
    [void][Console]::ReadKey($true)
}

function Start-ZipScan([string]$ZipPath, [string]$Inner) {
    Get-Dim
    Reset-Screen
    Draw-Header
    Put 4 4 ((Grad '[ Scanning ZIP ]' 4 $script:CW) + "${DIM}   $Inner${FG_RESET}")
    Put 6 4 "${DIM}ESC = annulla${FG_RESET}"
    Draw-Footer 'analisi archivio...'
    Show-Frame

    $prefix = if ($Inner) { $Inner.Trim('/') + '/' } else { '' }
    $list   = [System.Collections.Generic.List[object]]::new()
    $zip    = $null
    try {
        $zip = [IO.Compression.ZipFile]::OpenRead($ZipPath)
        $i = 0
        foreach ($e in $zip.Entries) {
            $i++
            $raw  = $e.FullName
            $full = $raw -replace '\\', '/'   # alcuni ZIP usano '\', altri '/'
            if ($full -notlike '*.ahk') { continue }
            if ($prefix -and -not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
            if (($i % 10) -eq 0 -or $i -eq $zip.Entries.Count) {
                Draw-Progress 8 $i $zip.Entries.Count 'voci'
                Show-Frame
            }
            $head = ''
            try {
                $sr = [IO.StreamReader]::new($e.Open(), [Text.Encoding]::UTF8, $true)
                try { $head = $sr.ReadToEnd() } finally { $sr.Dispose() }
            } catch { }
            $risk = Get-Risk $head
            $list.Add([PSCustomObject]@{
                Name     = [IO.Path]::GetFileName($full)
                Path     = (Join-Path $ZipPath ($full -replace '/', '\'))
                Dir      = $Inner
                Modified = $e.LastWriteTime.DateTime
                Created  = $e.LastWriteTime.DateTime
                Accessed = $e.LastWriteTime.DateTime
                Bytes    = [long]$e.Length
                Attr     = 'ZIP'
                Ver      = (Get-AhkVersionFromHead $head)
                Kind     = [string]$risk.Kind
                Score    = [int]$risk.Score
                Risk     = [string]$risk.Tags
                Hash     = $null
                ZipPath  = $ZipPath
                Entry    = $raw
            })
        }
    } catch {
        Show-PathError 'Cannot read the ZIP.'
        return
    } finally {
        if ($zip) { $zip.Dispose() }
    }

    $script:Results  = $list.ToArray()
    $script:Filter   = ''
    $script:RiskOnly = $false
    $res = $script:Results
    if ($res.Count -gt 0) {
        $dups = @($res | Group-Object { '{0}|{1}' -f $_.Name.ToLower(), $_.Bytes } | Where-Object { $_.Count -gt 1 }).Count
        $sum  = ($res | Measure-Object -Property Bytes -Sum).Sum
        $risk = @($res | Where-Object { $_.Score -ge 3 }).Count
    } else { $dups = 0; $sum = 0; $risk = 0 }
    $script:Stats = @{
        Total = $res.Count
        V1 = @($res | Where-Object { $_.Ver -like 'v1*' }).Count
        V2 = @($res | Where-Object { $_.Ver -like 'v2*' }).Count
        Unk = @($res | Where-Object { $_.Ver -notlike 'v1*' -and $_.Ver -notlike 'v2*' }).Count
        Bytes = $sum
        Dups = $dups
        Risk = $risk
        Secs = 0
        Label = $ZipPath
        Partial = $false
    }
    if ($res.Count -gt 0) { Show-Results } else { Show-PathError 'No .ahk files in that ZIP folder.' }
}

function Start-CustomScan {
    Reset-Screen
    Draw-Header
    Put 4 4 (Grad '[ Custom folder ]' 4 $script:CW)
    Put 6 4 "${DIM}Paste a folder path or a path inside a ZIP, then press Enter.${FG_RESET}"
    Draw-Footer 'enter = conferma'
    $p = Read-Text 8 'path >'
    if (-not $p) { return }
    $p = $p.TrimEnd('\', '/')

    # Explorer shows ZIP contents as folders. .NET cannot open them that way.
    if ($p -match '^(.+\.zip)[\\/](.+)$') {
        $zipPath = $Matches[1]
        $inner   = ($Matches[2] -replace '\\', '/').Trim('/')
        if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) {
            Show-PathError 'ZIP archive not found.'
            return
        }
        Start-ZipScan $zipPath $inner
        return
    }

    if (-not (Test-Path -LiteralPath $p -PathType Container)) {
        Show-PathError 'Folder not found.'
        return
    }
    Start-Scan @($p) $p
}

# ---------------------------------------------------------------
#  Risultati
# ---------------------------------------------------------------
function Get-View {
    $items = @($script:Results)
    if ($script:RiskOnly) { $items = @($items | Where-Object { $_.Score -ge 3 }) }
    if ($script:Filter) {
        $f = $script:Filter
        $items = @($items | Where-Object {
            $_.Name.IndexOf($f, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            $_.Path.IndexOf($f, [StringComparison]::OrdinalIgnoreCase) -ge 0
        })
    }
    switch ($script:Opt.Sort) {
        'Name'  { $items | Sort-Object Name }
        'Size'  { $items | Sort-Object Bytes -Descending }
        'Path'  { $items | Sort-Object Path }
        default { $items | Sort-Object Modified -Descending }
    }
}

function Draw-Results($View, [int]$Sel, [int]$Top, [int]$Pg) {
    $st = $script:Stats
    $CW = $script:CW
    Draw-Header
    Put 3 4 ((Grad '[ Results ]' 4 $CW) + "${DIM}   $($st.Label)${FG_RESET}")

    $sum = '{0} files   v1: {1}   v2: {2}   ?: {3}   total {4}   duplicates: {5}   flagged: {6}   scan {7}s' -f `
           $st.Total, $st.V1, $st.V2, $st.Unk, (Fmt-Size $st.Bytes), $st.Dups, $st.Risk, $st.Secs
    if ($st.Partial) { $sum += '   partial' }
    Put 4 4 "${DIM}${sum}${FG_RESET}"

    if ($script:Filter) { $flt = $script:Filter } else { $flt = 'none' }
    if ($script:RiskOnly) { $ro = 'ON' } else { $ro = 'OFF' }
    Put 5 4 "${DIM}sort: ${ACC}$($script:Opt.Sort)${DIM}    filter: ${ACC}${flt}${DIM}    flagged only: ${ACC}${ro}${FG_RESET}"

    $locW = [Math]::Max(8, $CW - 4 - 67 - 1)
    $hdr  = '  ' + ('{0,4} ' -f '#') + 'VER ' + (' {0,9}  {1,-16}  {2,-24}  ' -f 'SIZE', 'MODIFIED', 'NAME') + 'LOCATION'
    Put 6 4 "${DIM}${hdr}${FG_RESET}"
    Put 7 4 (Grad ($BOX_H * ($CW - 8)) 4 $CW)

    $inv = [Globalization.CultureInfo]::InvariantCulture
    for ($i = 0; $i -lt $Pg; $i++) {
        $idx = $Top + $i
        $row = 8 + $i
        if ($idx -ge $View.Count) { Put $row 4 ''; continue }
        $n = $View[$idx]
        $a = ('{0,4} ' -f ($idx + 1))
        $v = $n.Ver.PadRight(3)
        if ($n.Score -ge 3) { $v += '!' } else { $v += ' ' }
        $vc = if ($n.Score -ge 3) { $BAD } else { Get-VerColor $n.Ver }
        $b = (' {0,9}  {1}  {2}  ' -f (Fmt-Size $n.Bytes), $n.Modified.ToString('yyyy-MM-dd HH:mm', $inv), (Fit $n.Name 24 -Pad))
        $c = Fit $n.Dir $locW -Tail
        if ($idx -eq $Sel) {
            Put-Sel $row 4 "${ACC}${PTR} ${WHITE}${a}${vc}${v}${WHITE}${b}${c}"
        } else {
            Put $row 4 ('  ' + (Grad $a 6 $CW) + $vc + $v + $FG_RESET + (Grad ($b + $c) 15 $CW))
        }
    }

    Put (8 + $Pg) 4 (Grad ($BOX_H * ($CW - 8)) 4 $CW)
    if ($View.Count -gt 0) {
        Put (9 + $Pg) 4 ("${DIM}path  ${WHITE}" + (Fit $View[$Sel].Path ($CW - 14) -Tail) + $FG_RESET)
        $to    = [Math]::Min($Top + $Pg, $View.Count)
        $pages = [Math]::Max(1, [int][Math]::Ceiling($View.Count / [double]$Pg))
        $cur   = [Math]::Min($pages, [int][Math]::Floor($Top / [double]$Pg) + 1)
        $info  = '{0}-{1} of {2}   page {3}/{4}' -f ($Top + 1), $to, $View.Count, $cur, $pages
    } else {
        Put (9 + $Pg) 4 ''
        $info = 'no files match the filter'
    }
    Put (10 + $Pg) 4 "${DIM}${info}${FG_RESET}"
    Draw-Footer "${UP}${DN} move   pgup/pgdn page   enter details   s sort   / filter   x flagged   0 back"
    Show-Frame
}

function Show-Results {
    $sel = 0; $top = 0; $redraw = $true
    while ($true) {
        Get-Dim
        if ($redraw) { Reset-Screen; $redraw = $false }
        $view = @(Get-View)
        $pg   = [Math]::Max(5, $script:CH - 12)
        if ($view.Count -gt 0) { $sel = [Math]::Min($sel, $view.Count - 1) } else { $sel = 0 }
        if ($sel -lt $top)        { $top = $sel }
        if ($sel -ge $top + $pg)  { $top = $sel - $pg + 1 }
        $top = [Math]::Max(0, [Math]::Min($top, [Math]::Max(0, $view.Count - $pg)))

        Draw-Results $view $sel $top $pg

        $k = [Console]::ReadKey($true)
        switch ($k.Key) {
            'UpArrow'   { if ($sel -gt 0) { $sel-- } }
            'DownArrow' { if ($sel -lt $view.Count - 1) { $sel++ } }
            'PageUp'    { $sel = [Math]::Max(0, $sel - $pg) }
            'PageDown'  { $sel = [Math]::Min([Math]::Max(0, $view.Count - 1), $sel + $pg) }
            'Home'      { $sel = 0 }
            'End'       { $sel = [Math]::Max(0, $view.Count - 1) }
            'Enter'     { if ($view.Count -gt 0) { Show-Details $view[$sel]; $redraw = $true } }
            'Escape'    { return }
            'Backspace' { return }
            default {
                $c = [string]$k.KeyChar
                if ($c -eq '0') { return }
                elseif ($c -eq 'x' -or $c -eq 'X') {
                    $script:RiskOnly = -not $script:RiskOnly
                    $sel = 0; $top = 0
                }
                elseif ($c -eq 's' -or $c -eq 'S') {
                    $o = @('Date', 'Name', 'Size', 'Path')
                    $script:Opt.Sort = $o[([array]::IndexOf($o, $script:Opt.Sort) + 1) % $o.Count]
                    $sel = 0; $top = 0
                }
                elseif ($c -eq '/') {
                    $script:Filter = Read-Text 5 'filter >'
                    $sel = 0; $top = 0; $redraw = $true
                }
            }
        }
    }
}

function Show-Details($it) {
    $prev   = @(Get-Preview $it $script:Opt.Preview)
    $others = @($script:Results | Where-Object { $_.Name -eq $it.Name -and $_.Bytes -eq $it.Bytes -and $_.Path -ne $it.Path } | Select-Object -First 3)
    $msg    = ''
    $inv    = [Globalization.CultureInfo]::InvariantCulture
    Reset-Screen
    while ($true) {
        Get-Dim
        $CW = $script:CW; $CH = $script:CH
        Draw-Header
        Put 3 4 (Grad ('[ ' + $it.Name + ' ]') 4 $CW)

        $kv = @(
            , @('location', $it.Dir)
            , @('type', $it.Kind)
            , @('version', (Get-VerText $it.Ver))
            , @('flagged', $(if ($it.Score -ge 3) { "${BAD}$($it.Risk) score $($it.Score)${FG_RESET}" } else { "${GOOD}none${FG_RESET}" }))
            , @('size', ('{0}  {1:N0} bytes' -f (Fmt-Size $it.Bytes), $it.Bytes))
            , @('created', $it.Created.ToString('yyyy-MM-dd HH:mm:ss', $inv))
            , @('modified', $it.Modified.ToString('yyyy-MM-dd HH:mm:ss', $inv))
            , @('last access', $it.Accessed.ToString('yyyy-MM-dd HH:mm:ss', $inv))
            , @('attributes', $it.Attr)
        )
        $r = 5
        foreach ($pair in $kv) {
            Put $r 4 ("${DIM}" + $pair[0].PadRight(15) + "${WHITE}" + (Fit $pair[1] ($CW - 24) -Tail) + $FG_RESET)
            $r++
        }
        if ($it.Hash) { $hv = "${ACC}$($it.Hash)" } else { $hv = "${DIM}press H to compute hash, read only" }
        Put $r 4 ("${DIM}" + 'sha256'.PadRight(15) + $hv + $FG_RESET)
        $r++
        if ($others.Count -gt 0) {
            Put $r 4 ("${DIM}" + 'duplicates'.PadRight(15) + "${WARN}same name and size in other folders:${FG_RESET}")
            $r++
            foreach ($o in $others) {
                Put $r 4 ("${DIM}" + ''.PadRight(15) + (Fit $o.Path ($CW - 24) -Tail) + $FG_RESET)
                $r++
            }
        } else {
            Put $r 4 ("${DIM}" + 'duplicates'.PadRight(15) + 'none, same name and size' + $FG_RESET)
            $r++
        }

        $r++
        Put $r 4 (Grad ($BOX_H * ($CW - 8)) 4 $CW)
        $r++
        $last = $CH - 3
        $ln   = 0
        while ($r -le $last) {
            if ($ln -lt $prev.Count) {
                Put $r 4 ("${DIM}" + ('{0,3} ' -f ($ln + 1)) + (Grad (Fit $prev[$ln] ($CW - 14)) 8 $CW))
            } else {
                Put $r 4 ''
            }
            $r++; $ln++
        }
        Put ($CH - 2) 4 "${WARN}${msg}${FG_RESET}"
        Draw-Footer 'h = sha256   c = copy path   o = show in Explorer   0 / esc = back'
        Show-Frame

        $k = [Console]::ReadKey($true)
        $msg = ''
        if ($k.Key -eq 'Escape' -or $k.Key -eq 'Backspace' -or $k.Key -eq 'Enter') { return }
        $c = [string]$k.KeyChar
        if ($c -eq '0') { return }
        elseif ($c -eq 'h' -or $c -eq 'H') {
            if ($it.ZipPath) {
                try {
                    $sha = [Security.Cryptography.SHA256]::Create()
                    $zip = [IO.Compression.ZipFile]::OpenRead($it.ZipPath)
                    try {
                        $e = $zip.GetEntry($it.Entry)
                        $s = $e.Open()
                        try { $it.Hash = [BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '') }
                        finally { $s.Dispose() }
                    } finally { $zip.Dispose(); $sha.Dispose() }
                } catch { $msg = 'cannot read the ZIP entry' }
            } else {
                $h = (Get-FileHash -LiteralPath $it.Path -Algorithm SHA256).Hash
                if ($h) { $it.Hash = $h } else { $msg = 'cannot read the file' }
            }
        }
        elseif ($c -eq 'c' -or $c -eq 'C') {
            try { Set-Clipboard -Value $it.Path -ErrorAction Stop; $msg = 'path copied to clipboard' }
            catch { $msg = 'clipboard unavailable' }
        }
        elseif ($c -eq 'o' -or $c -eq 'O') {
            $target = if ($it.ZipPath) { $it.ZipPath } else { $it.Path }
            Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $target)
        }
    }
}

# ---------------------------------------------------------------
#  Menu principale
# ---------------------------------------------------------------
function Get-MainItems {
    if ($script:Results.Count -gt 0) { $cnt = '{0} files in memory' -f $script:Results.Count }
    else { $cnt = 'no scan yet' }
    @(
        [PSCustomObject]@{ Key = '1'; Label = 'Scan';                 Value = (Get-TargetLabel) }
        [PSCustomObject]@{ Key = '2'; Label = 'Scan custom folder';   Value = '' }
        [PSCustomObject]@{ Key = '3'; Label = 'Last results';         Value = $cnt }
    )
}

function Show-Main {
    $sel = 0; $redraw = $true
    while ($true) {
        Get-Dim
        if ($redraw) { Reset-Screen; $redraw = $false }
        $items = @(Get-MainItems)
        Draw-Header
        Draw-Art
        Draw-Menu $items $sel 11
        Draw-Footer "${UP}${DN} move   enter select   1-3 shortcuts   esc exit"
        Show-Frame

        $k = Read-KeyBlink $script:PromptRow $script:PromptCol
        $choice = $null
        switch ($k.Key) {
            'Escape'    { return }
            'Backspace' { return }
            'UpArrow'   { $sel = ($sel - 1 + $items.Count) % $items.Count }
            'DownArrow' { $sel = ($sel + 1) % $items.Count }
            'Enter'     { $choice = $items[$sel].Key }
            default     { $c = [string]$k.KeyChar; if ($items.Key -contains $c) { $choice = $c } }
        }
        switch ($choice) {
            '1' { Start-Scan (Get-Roots) (Get-TargetLabel); $redraw = $true }
            '2' { Start-CustomScan; $redraw = $true }
            '3' {
                if ($script:Results.Count -gt 0) { Show-Results }
                else { Show-Notice 'No results: run a scan first.' }
                $redraw = $true
            }
        }
    }
}

# ---------------------------------------------------------------
#  Avvio
# ---------------------------------------------------------------
try {
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
    $Host.UI.RawUI.WindowTitle = 'AHK Scanner - made by @rifinire'
    try {
        $raw = $Host.UI.RawUI
        if ($raw.BufferSize.Width -lt 120) {
            $raw.BufferSize = New-Object System.Management.Automation.Host.Size(120, [Math]::Max($raw.BufferSize.Height, 3000))
        }
        $raw.WindowSize = New-Object System.Management.Automation.Host.Size(120, 36)
    } catch { }
    [Console]::CursorVisible = $false

    Show-Main
}
finally {
    [Console]::CursorVisible = $true
    [Console]::Write("${CSI}0m${CSI}2J${CSI}H")
}
