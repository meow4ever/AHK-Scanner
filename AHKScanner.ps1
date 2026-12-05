# ================================================================
#  AHK SCANNER  -  made by @rifinire
#  SOLA LETTURA: non crea, non modifica e non elimina nessun file.
#  (niente .txt, niente .csv, niente log: tutto resta in memoria)
#
#  Avvio:  powershell -ExecutionPolicy Bypass -File .\AHKScanner.ps1
#  Consigliato: Windows Terminal (colori 24-bit)
#  File volutamente solo ASCII: i simboli sono creati con [char].
# ================================================================

$ErrorActionPreference = 'SilentlyContinue'
try { Add-Type -AssemblyName System.IO.Compression.FileSystem } catch { }

if ($Host.Name -ne 'ConsoleHost') {
    Write-Host 'Apri una finestra normale di PowerShell / Windows Terminal (non la ISE).'
    return
}

# ---------------------------------------------------------------
#  Stato
# ---------------------------------------------------------------
$script:Opt       = @{ AllDrives = $false; SkipSys = $true; Sort = 'Date'; Preview = 20 }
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
#  Colori / simboli  (palette presa da TerminalMenu: bg #010101,
#  testo con gradiente chiaro -> scuro, accento viola)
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
$SEL_BG   = "${CSI}48;2;38;24;56m"   # viola scuro dietro la riga selezionata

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
    # Gradiente identico a TerminalMenu: (232,232,235) -> (52,55,62)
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
    # Riga selezionata: sfondo viola, testo chiaro, ripristino dello sfondo nero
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
        'v1'    { 'AutoHotkey v1 (dichiarata con #Requires)' }
        'v2'    { 'AutoHotkey v2 (dichiarata con #Requires)' }
        'v1?'   { 'probabilmente v1 (dedotta dalla sintassi)' }
        'v2?'   { 'probabilmente v2 (dedotta dalla sintassi)' }
        default { 'sconosciuta' }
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
    # Attende un tasto mostrando il cursore viola lampeggiante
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
    Put ($script:PromptRow + 3) 4 "${DIM}premi un tasto...${FG_RESET}"
    Show-Frame
    [void][Console]::ReadKey($true)
}

# ---------------------------------------------------------------
#  Analisi file (solo lettura)
# ---------------------------------------------------------------
function Get-AhkHead([string]$Path) {
    # Una sola lettura di 8 KB: serve sia alla versione sia al controllo pattern
    try {
        $fs = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $buf = New-Object byte[] 8192
            $n   = $fs.Read($buf, 0, $buf.Length)
            if ($n -ge 2 -and $buf[0] -eq 0xFF -and $buf[1] -eq 0xFE) {
                return [Text.Encoding]::Unicode.GetString($buf, 0, $n)
            }
            return [Text.Encoding]::UTF8.GetString($buf, 0, $n)
        } finally { $fs.Dispose() }
    } catch { return '' }
}

function Get-AhkVersionFromHead([string]$head) {
    if (-not $head) { return '?' }
    if ($head -match '(?im)^\s*#Requires\s+AutoHotkey\s+v?2') { return 'v2' }
    if ($head -match '(?im)^\s*#Requires\s+AutoHotkey\s+v?1') { return 'v1' }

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
    [PSCustomObject]@{ Tag = 'download'; Score = 3; RE = '(?i)(URLDownloadToFile|DownloadString|WinHttpRequest|MSXML2\.XMLHTTP|InternetOpen|InternetReadFile)' }
    [PSCustomObject]@{ Tag = 'exec';     Score = 2; RE = '(?i)\b(RunWait|ShellExecute|powershell(?:\.exe)?|cmd\.exe|Process\.Start)\b' }
    [PSCustomObject]@{ Tag = 'dynamic';  Score = 3; RE = '(?i)\b(Invoke-Expression|IEXEC|DllCall|LoadLibrary|GetProcAddress|VirtualAlloc)\b' }
    [PSCustomObject]@{ Tag = 'net';      Score = 2; RE = '(?i)\b(Socket|Winsock|Http\.Get|Http\.Post|WebSocket)\b' }
)

function Get-Risk([string]$head) {
    # Rilevamento euristico, sola lettura: nessun codice viene eseguito
    if (-not $head) { return @{ Score = 0; Tags = '' } }
    $score = 0
    $tags  = New-Object System.Collections.Generic.List[string]
    foreach ($rule in $script:RiskRules) {
        if ($head -match $rule.RE) { $score += $rule.Score; $tags.Add($rule.Tag) }
    }
    return @{ Score = $score; Tags = ($tags -join ', ') }
}

function Add-PreviewLines($Reader, [int]$Lines, $Out) {
    while ($Out.Count -lt $Lines -and -not $Reader.EndOfStream) {
        $l = $Reader.ReadLine()
        if ($l.Length -gt 300) { $l = $l.Substring(0, 300) }
        $l = ($l -replace "`t", '    ') -replace '[\x00-\x1F\x7F]', ''   # via sequenze di controllo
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
#  Scansione (solo lettura, ESC per annullare)
# ---------------------------------------------------------------
function Get-TargetLabel {
    if ($script:Opt.AllDrives) { 'tutti i dischi fissi' } else { 'C:\' }
}

function Get-Roots {
    if ($script:Opt.AllDrives) {
        @([IO.DriveInfo]::GetDrives() |
            Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } |
            ForEach-Object { $_.RootDirectory.FullName })
    } else {
        @('C:\')
    }
}

function Invoke-Scan([string[]]$Roots, [string]$Label) {
    Get-Dim
    Reset-Screen
    Draw-Header
    Put 4 4 ((Grad '[ Scanning ]' 4 $script:CW) + "${DIM}   $Label${FG_RESET}")
    Put 6 4 "${DIM}ESC = annulla${FG_RESET}"
    Draw-Footer 'scansione in corso...'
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
                # il filtro di Windows e' "largo": ricontrollo l'estensione esatta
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
            Put 10 4 ("${DIM}cartelle   ${WHITE}" + ('{0:N0}' -f $dirs) + $FG_RESET)
            Put 11 4 ("${DIM}trovati    ${ACC}$($found.Count)${FG_RESET}")
            Put 12 4 ("${DIM}tempo      ${WHITE}" + ('{0:N1}s' -f $sw.Elapsed.TotalSeconds) + $FG_RESET)
            Put 14 4 ("${DIM}" + (Fit $d.FullName ($script:CW - 10) -Tail) + $FG_RESET)
            Show-Frame
            if ([Console]::KeyAvailable) {
                $k = [Console]::ReadKey($true)
                if ($k.Key -eq 'Escape') { $cancel = $true; break }
            }
        }
    }

    # Analisi dei file trovati (una sola lettura di 8 KB per file)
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
        Put 6 4 "${WARN}Nessun file .ahk trovato (o scansione annullata).${FG_RESET}"
        Put 8 4 "${DIM}premi un tasto...${FG_RESET}"
        Draw-Footer 'any key'
        Show-Frame
        [void][Console]::ReadKey($true)
    }
}

function Show-PathError([string]$Msg) {
    Put 10 4 "${BAD}${Msg}${FG_RESET}"
    Put 11 4 "${DIM}premi un tasto...${FG_RESET}"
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
                try {
                    $buf = New-Object char[] 8192
                    $n = $sr.Read($buf, 0, $buf.Length)
                    if ($n -gt 0) { $head = -join $buf[0..($n - 1)] }
                } finally { $sr.Dispose() }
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
                Score    = [int]$risk.Score
                Risk     = [string]$risk.Tags
                Hash     = $null
                ZipPath  = $ZipPath
                Entry    = $raw
            })
        }
    } catch {
        Show-PathError 'Impossibile leggere lo ZIP.'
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
    if ($res.Count -gt 0) { Show-Results } else { Show-PathError 'Nessun file .ahk in quella cartella dello ZIP.' }
}

function Start-CustomScan {
    Reset-Screen
    Draw-Header
    Put 4 4 (Grad '[ Custom folder ]' 4 $script:CW)
    Put 6 4 "${DIM}Incolla il percorso della cartella o dello ZIP e premi Invio.${FG_RESET}"
    Draw-Footer 'enter = conferma'
    $p = Read-Text 8 'path >'
    if (-not $p) { return }
    $p = $p.TrimEnd('\', '/')

    # Explorer mostra i file dentro gli ZIP come cartelle: .NET non li apre.
    if ($p -match '^(.+\.zip)[\\/](.+)$') {
        $zipPath = $Matches[1]
        $inner   = ($Matches[2] -replace '\\', '/').Trim('/')
        if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) {
            Show-PathError 'Archivio ZIP non trovato.'
            return
        }
        Start-ZipScan $zipPath $inner
        return
    }

    if (-not (Test-Path -LiteralPath $p -PathType Container)) {
        Show-PathError 'Cartella non trovata.'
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

    $sum = '{0} file   v1: {1}   v2: {2}   ?: {3}   totale {4}   duplicati: {5}   sospetti: {6}   scan {7}s' -f `
           $st.Total, $st.V1, $st.V2, $st.Unk, (Fmt-Size $st.Bytes), $st.Dups, $st.Risk, $st.Secs
    if ($st.Partial) { $sum += '   (parziale)' }
    Put 4 4 "${DIM}${sum}${FG_RESET}"

    if ($script:Filter) { $flt = $script:Filter } else { $flt = '(nessuno)' }
    if ($script:RiskOnly) { $ro = 'ON' } else { $ro = 'OFF' }
    Put 5 4 "${DIM}ordina: ${ACC}$($script:Opt.Sort)${DIM}    filtro: ${ACC}${flt}${DIM}    solo-sospetti: ${ACC}${ro}${FG_RESET}"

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
        $info  = '{0}-{1} di {2}   pag {3}/{4}' -f ($Top + 1), $to, $View.Count, $cur, $pages
    } else {
        Put (9 + $Pg) 4 ''
        $info = 'nessun file corrisponde al filtro'
    }
    Put (10 + $Pg) 4 "${DIM}${info}${FG_RESET}"
    Draw-Footer "${UP}${DN} muovi   pgup/pgdn pagina   enter dettagli   s ordina   / filtro   x sospetti   0 indietro"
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
                    $script:Filter = Read-Text 5 'filtro >'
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
            , @('versione', (Get-VerText $it.Ver))
            , @('sospetto', $(if ($it.Score -ge 3) { "${BAD}$($it.Risk) (punteggio $($it.Score))${FG_RESET}" } else { "${GOOD}nessuno${FG_RESET}" }))
            , @('dimensione', ('{0}  ({1:N0} byte)' -f (Fmt-Size $it.Bytes), $it.Bytes))
            , @('creato', $it.Created.ToString('yyyy-MM-dd HH:mm:ss', $inv))
            , @('modificato', $it.Modified.ToString('yyyy-MM-dd HH:mm:ss', $inv))
            , @('ultimo accesso', $it.Accessed.ToString('yyyy-MM-dd HH:mm:ss', $inv))
            , @('attributi', $it.Attr)
        )
        $r = 5
        foreach ($pair in $kv) {
            Put $r 4 ("${DIM}" + $pair[0].PadRight(15) + "${WHITE}" + (Fit $pair[1] ($CW - 24) -Tail) + $FG_RESET)
            $r++
        }
        if ($it.Hash) { $hv = "${ACC}$($it.Hash)" } else { $hv = "${DIM}premi H per calcolarlo (sola lettura)" }
        Put $r 4 ("${DIM}" + 'sha256'.PadRight(15) + $hv + $FG_RESET)
        $r++
        if ($others.Count -gt 0) {
            Put $r 4 ("${DIM}" + 'duplicati'.PadRight(15) + "${WARN}stesso nome e dimensione in altre cartelle:${FG_RESET}")
            $r++
            foreach ($o in $others) {
                Put $r 4 ("${DIM}" + ''.PadRight(15) + (Fit $o.Path ($CW - 24) -Tail) + $FG_RESET)
                $r++
            }
        } else {
            Put $r 4 ("${DIM}" + 'duplicati'.PadRight(15) + 'nessuno (stesso nome e dimensione)' + $FG_RESET)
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
        Draw-Footer 'h = sha256   c = copia percorso   o = mostra in Esplora file   0 / esc = indietro'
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
                } catch { $msg = 'impossibile leggere la voce dello ZIP' }
            } else {
                $h = (Get-FileHash -LiteralPath $it.Path -Algorithm SHA256).Hash
                if ($h) { $it.Hash = $h } else { $msg = 'impossibile leggere il file' }
            }
        }
        elseif ($c -eq 'c' -or $c -eq 'C') {
            try { Set-Clipboard -Value $it.Path -ErrorAction Stop; $msg = 'percorso copiato negli appunti' }
            catch { $msg = 'appunti non disponibili' }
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
    if ($script:Results.Count -gt 0) { $cnt = '{0} file in memoria' -f $script:Results.Count }
    else { $cnt = 'ancora nessuna scansione' }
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
        Draw-Footer "${UP}${DN} muovi   enter seleziona   1-3 scorciatoia   esc esci"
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
                else { Show-Notice 'Nessun risultato: avvia prima una scansione.' }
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
