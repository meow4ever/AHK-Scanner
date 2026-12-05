<div align="center">

<img src="https://readme-typing-svg.demolab.com?font=JetBrains+Mono&weight=700&size=24&pause=1100&color=FFFFFF&center=true&vCenter=true&width=850&lines=AHK+Scanner;Read-Only+.ahk+Discovery;Terminal+UI+%7C+ANSI+24-Bit;Built+in+Italy+%F0%9F%87%AE%F0%9F%87%B9" alt="AHK Scanner" />

<br/>

![status](https://img.shields.io/badge/status-active-9CA3AF?style=for-the-badge)
![visibility](https://img.shields.io/badge/visibility-public-9CA3AF?style=for-the-badge)

<br/>

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>

### `whoami`

```bash
$ ./ahk-scanner --identify
```

```yaml
Project   :  AHK Scanner
Handle    :  meow4ever
Role      :  Read-only filesystem tooling / terminal UI
Location  :  Italy
Stack     :  PowerShell / Windows Terminal / ANSI 24-bit
Status    :  [ PUBLIC ] - nothing is written, ever
Credit    :  made by @rifinire
```

---

## about

A read-only `.ahk` file scanner with a terminal-style interface built on raw ANSI escape sequences. It walks the disk with an explicit stack, skips junctions and symlinks, excludes system folders, and keeps every result in memory. No `.txt`, no `.csv`, no logs - the only output is the screen.

Each file is read in full, once, to derive the AutoHotkey version and run a cheat heuristic over every line. Flags include memory, hook, overlay, mousevent, mouseclicking, selfdestruct, injection, clicker, vision, aimbot, autoclick, hotkey, keys, process, timing, gui, sleep and suspend. A script is flagged only when a strong signal is backed by enough supporting signals. Binaries renamed to `.ahk` are detected by magic bytes and never flagged. On demand it also produces a preview and a SHA256 hash. Results are sortable, filterable and openable in Explorer.

A path like `archive.zip\folder` works too: Explorer shows ZIP contents as folders, so the scanner opens the archive and reads the entries in place - nothing is extracted to disk.

The UI takes its palette from TerminalMenu: `#010101` background, horizontal glyph gradient, violet `#a882f5` accent, blinking cursor and box-drawing borders.

<div align="center">

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>

## quick start

One-liner, straight from the repo:

```powershell
powershell -ExecutionPolicy Bypass -Command "Invoke-Expression (Invoke-RestMethod 'https://raw.githubusercontent.com/meow4ever/AHK-Scanner/main/AHKScanner.ps1')"
```

Or local, after cloning:

```powershell
powershell -ExecutionPolicy Bypass -File .\AHKScanner.ps1
```

Recommended: Windows Terminal for 24-bit colour. The script refuses to run outside `ConsoleHost`. Not ISE.

| Setting | Value |
| :------ | :---- |
| Default target | all ready local drives, detected at startup: fixed disks and removable media |
| Custom target | menu option `2` - paste any folder path, or a path inside a `.zip` copied from Explorer |
| Cancel scan | `ESC` |
| Exit | `ESC` from the main menu |

<div align="center">

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>

## files

| File | Role |
| :--- | :--- |
| `AHKScanner.ps1` | Whole tool: UI, scanner, analysis, results and details views |

## controls

| Input | Action |
| :---- | :----- |
| `1` | Scan target drives |
| `2` | Scan a custom folder |
| `3` | Last results |
| `ESC` | Exit |
| `↑` / `↓`, `PgUp` / `PgDn` | Move through results |
| `Enter` | File details, preview and SHA256 |
| `s` | Change sort order |
| `/` | Filter by name or path |
| `x` | Show only flagged files |
| `h` / `c` / `o` | Hash / copy path / show in Explorer |

<div align="center">

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>

## stack

<div align="center">

![PowerShell](https://img.shields.io/badge/PowerShell-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-0078D6?style=for-the-badge&logo=windows&logoColor=white)
![Windows Terminal](https://img.shields.io/badge/Windows_Terminal-000000?style=for-the-badge&logo=windows-terminal&logoColor=white)
![Git](https://img.shields.io/badge/Git-F05032?style=for-the-badge&logo=git&logoColor=white)

</div>

<div align="center">

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>

<div align="center">

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>

## contact

<div align="center">

<a href="https://discord.com/users/917198328956084264"><img src="https://img.shields.io/badge/Discord-100000?style=for-the-badge&logo=discord&logoColor=5865F2" alt="Discord" /></a>
<a href="https://github.com/meow4ever"><img src="https://img.shields.io/badge/GitHub-100000?style=for-the-badge&logo=github&logoColor=white" alt="GitHub" /></a>

<br/>
<br/>

| Platform | Handle |
| :------- | :----- |
| **Discord** | `917198328956084264` |
| **GitHub** | [`@meow4ever`](https://github.com/meow4ever) |

<br/>

```text
 /\_/\
( o.o )
 > ^ <
```

<br/>

<sub>Read-only. No file is created, modified or deleted.</sub>

<br/>

<sub><i>"Code doesn't lie. Only to those who don't read it."</i></sub>

<br/>

<img src="https://capsule-render.vercel.app/api?type=rect&color=0:9CA3AF,50:FFFFFF,100:9CA3AF&height=3&width=100%" alt="" />

</div>
