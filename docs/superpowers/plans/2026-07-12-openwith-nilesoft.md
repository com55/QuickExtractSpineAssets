# Open With + Nilesoft Shell Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Surface Quick Extract at the top level of the Windows 11 context menu via the "Open with" submenu, and give Nilesoft Shell users a documented + scripted way to add a native "Quick Extract" item.

**Architecture:** Three independent deliverables: (1) new per-user registry entries in the Inno Setup script that register the app in the "Open with" list for `.bundle` without claiming the default association; (2) a standalone PowerShell helper that writes a Nilesoft Shell import file and registers it in `shell.nss` idempotently; (3) README documentation for both, with Nilesoft framed as an advanced-user option.

**Tech Stack:** Inno Setup (`.iss` registry section), Windows PowerShell 5.1, Nilesoft Shell `.nss` config syntax, Markdown.

**Spec:** `docs/superpowers/specs/2026-07-12-openwith-nilesoft-design.md`

## Global Constraints

- Installer stays per-user, no admin: all registry roots are `HKA` (= HKCU under `PrivilegesRequired=lowest`).
- Never write the `.bundle` default value — no default file association, double-click behavior unchanged.
- The installer must not touch Nilesoft Shell config; the helper script is standalone and opt-in.
- PowerShell script must run on Windows PowerShell 5.1 (no `&&`, no ternary, no `-AsHashtable`).
- Nilesoft item block must match the user's proven shape: `title='Quick Extract'`, `image=\uE16A`, `type='file'`, `find='.bundle'`, `mode='multi_single'`, `args` using `@sel(true)`.
- The literal text `\uE16A` (backslash, u, E16A) must appear in `.nss` output and README snippets — NOT the decoded Unicode character.
- This repo currently has **zero commits**. Each commit step adds only the files named in that step; never `git add -A`.

---

### Task 1: Installer "Open with" registration

**Files:**
- Modify: `QuickExtractSpineAssets.iss` (append to `[Registry]` section, after line 61)

**Interfaces:**
- Consumes: existing `#define MyAppName / MyAppExeName` and task `contextmenu` in the same file.
- Produces: registry layout that Task 3's README text describes (`Open with → QuickExtractSpineAssets`).

- [ ] **Step 1: Append registry entries to the `[Registry]` section**

Add after the existing `...\command` line (line 61), keeping the same `Tasks: contextmenu` gate:

```ini
; "Open with" registration for .bundle — appears in the Open with submenu at the
; top level of the Windows 11 modern menu. Does NOT claim the default association.
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#MyAppName}"; Flags: uninsdeletekey; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#MyAppExeName},0"; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}\SupportedTypes"; ValueType: string; ValueName: ".bundle"; ValueData: ""; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\Applications\{#MyAppExeName}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""; Tasks: contextmenu
Root: HKA; Subkey: "Software\Classes\.bundle\OpenWithList\{#MyAppExeName}"; ValueType: none; Flags: uninsdeletekey; Tasks: contextmenu
```

Notes for the implementer:
- `uninsdeletekey` on the `Applications\{#MyAppExeName}` root entry removes the whole subtree at uninstall; the nested entries don't need their own flag.
- `ValueType: none` creates the `OpenWithList\...` key with no value — that is intentional; the key's existence is the registration.

- [ ] **Step 2: Compile check (skip if ISCC not installed locally)**

Run: `ISCC.exe /DMyAppVersion=0.0.1 QuickExtractSpineAssets.iss` — but only the parse matters; it will fail at `[Files]` if `dist\main.dist` doesn't exist. A missing-source failure AFTER the registry section parses is acceptable. A syntax error in `[Registry]` is not.

If `ISCC.exe` is not on PATH, skip; CI compiles it.

- [ ] **Step 3: Smoke-test the registry layout manually (throwaway HKCU keys)**

Apply the equivalent keys by hand, pointing at the dev interpreter so the entry is functional without a built exe:

```powershell
$app = 'HKCU:\Software\Classes\Applications\QuickExtractSpineAssets.exe'
New-Item -Path "$app\shell\open\command" -Force | Out-Null
New-Item -Path "$app\SupportedTypes" -Force | Out-Null
Set-ItemProperty -Path $app -Name 'FriendlyAppName' -Value 'QuickExtractSpineAssets'
New-ItemProperty -Path "$app\SupportedTypes" -Name '.bundle' -Value '' -PropertyType String -Force | Out-Null
Set-ItemProperty -Path "$app\shell\open\command" -Name '(Default)' -Value '"F:\_BA_Script\QuickExtractSpine\.venv\Scripts\pythonw.exe" "F:\_BA_Script\QuickExtractSpine\main.py" "%1"'
New-Item -Path 'HKCU:\Software\Classes\.bundle\OpenWithList\QuickExtractSpineAssets.exe' -Force | Out-Null
```

Then ask the user to right-click any `.bundle` file and confirm **Open with → QuickExtractSpineAssets** appears (note: Nilesoft Shell replaces the menu — check via the "Open with" submenu Nilesoft passes through, or the double-click "How do you want to open this file?" dialog).

Clean up afterwards:

```powershell
Remove-Item -Path 'HKCU:\Software\Classes\Applications\QuickExtractSpineAssets.exe' -Recurse -Force
Remove-Item -Path 'HKCU:\Software\Classes\.bundle\OpenWithList\QuickExtractSpineAssets.exe' -Force
```

- [ ] **Step 4: Commit**

```bash
git add QuickExtractSpineAssets.iss
git commit -m "feat: register app in Open with menu for .bundle files"
```

---

### Task 2: Nilesoft Shell helper script

**Files:**
- Create: `scripts/add_nilesoft_menu.ps1`

**Interfaces:**
- Consumes: nothing from other tasks. Reads `%LOCALAPPDATA%\QuickExtractSpineAssets\QuickExtractSpineAssets.exe` (installed mode) or `<repo>\.venv\Scripts\pythonw.exe` + `<repo>\main.py` (source mode), where `<repo>` = parent of `scripts/`.
- Produces: `imports\quick-extract.nss` inside the Nilesoft dir + an `import 'imports/quick-extract.nss'` line in `shell.nss`. README (Task 3) references the script path `scripts/add_nilesoft_menu.ps1` and these exact behaviors.

- [ ] **Step 1: Write the script**

Full content of `scripts/add_nilesoft_menu.ps1`:

```powershell
<#
.SYNOPSIS
Adds a "Quick Extract" context-menu item for .bundle files to Nilesoft Shell.

.DESCRIPTION
Writes imports\quick-extract.nss into the Nilesoft Shell folder and registers it
in shell.nss (idempotent - safe to re-run; re-running updates the item in place).
Requires write access to the Nilesoft Shell folder; if that folder is under
Program Files with default permissions, run from an elevated PowerShell.

.PARAMETER ShellDir
Folder containing shell.nss. Defaults to probing
"%ProgramFiles%\Nilesoft Shell" and "%ProgramFiles(x86)%\Nilesoft Shell".

.PARAMETER Mode
installed = use the installed app (%LOCALAPPDATA%\QuickExtractSpineAssets).
source    = use this repo's .venv\Scripts\pythonw.exe + main.py.
auto      = installed if present, else source. (default)

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\add_nilesoft_menu.ps1
#>
[CmdletBinding()]
param(
    [string]$ShellDir,
    [ValidateSet('auto', 'installed', 'source')]
    [string]$Mode = 'auto'
)

$ErrorActionPreference = 'Stop'

# --- locate Nilesoft Shell ------------------------------------------------
if (-not $ShellDir) {
    $candidates = @("$env:ProgramFiles\Nilesoft Shell", "${env:ProgramFiles(x86)}\Nilesoft Shell")
    foreach ($c in $candidates) {
        if ($c -and (Test-Path (Join-Path $c 'shell.nss'))) { $ShellDir = $c; break }
    }
}
if (-not $ShellDir -or -not (Test-Path (Join-Path $ShellDir 'shell.nss'))) {
    throw "Nilesoft Shell not found (no shell.nss). Pass -ShellDir <folder containing shell.nss>."
}
$shellNss = Join-Path $ShellDir 'shell.nss'

# --- resolve what the menu item should launch -------------------------------
$installedExe = Join-Path $env:LOCALAPPDATA 'QuickExtractSpineAssets\QuickExtractSpineAssets.exe'
$repoRoot     = Split-Path -Parent $PSScriptRoot
$sourcePyw    = Join-Path $repoRoot '.venv\Scripts\pythonw.exe'
$sourceMain   = Join-Path $repoRoot 'main.py'

if ($Mode -eq 'auto') {
    if (Test-Path $installedExe) { $Mode = 'installed' }
    elseif ((Test-Path $sourcePyw) -and (Test-Path $sourceMain)) { $Mode = 'source' }
    else { throw "Found neither the installed app ($installedExe) nor a source setup ($sourcePyw). Install the app or run 'uv sync' first." }
}

if ($Mode -eq 'installed') {
    if (-not (Test-Path $installedExe)) { throw "Installed app not found: $installedExe" }
    $cmdPath  = $installedExe
    $itemArgs = '@sel(true)'
} else {
    if (-not (Test-Path $sourcePyw))  { throw "Not found: $sourcePyw (run 'uv sync' in the repo first)" }
    if (-not (Test-Path $sourceMain)) { throw "Not found: $sourceMain" }
    $cmdPath  = $sourcePyw
    $itemArgs = '"{0}" @sel(true)' -f $sourceMain
}

# --- generate the import file ------------------------------------------------
$importRelPath = 'imports/quick-extract.nss'
$importFile    = Join-Path $ShellDir ($importRelPath -replace '/', '\')
$glyph         = [string][char]92 + 'uE16A'   # literal \uE16A in the .nss output

$itemBlock = @"
// Generated by QuickExtractSpineAssets scripts\add_nilesoft_menu.ps1 (mode: $Mode).
// Re-run that script to update; delete this file and its import line in shell.nss to remove.
item(title='Quick Extract'
     image=$glyph
     type='file'
     find='.bundle'
     mode='multi_single'
     cmd='$cmdPath'
     args='$itemArgs')
"@

# --- warn about pre-existing manual items (duplicate menu entries) -----------
$otherConfigs = @(Get-Item $shellNss)
$importsDir = Join-Path $ShellDir 'imports'
if (Test-Path $importsDir) {
    $otherConfigs += @(Get-ChildItem $importsDir -Filter '*.nss' | Where-Object { $_.FullName -ne $importFile })
}
$dupes = $otherConfigs | Select-String -Pattern 'Quick Extract' -SimpleMatch
foreach ($d in $dupes) {
    Write-Warning ("A 'Quick Extract' item already exists at {0}:{1} - the menu will show a duplicate until you remove that block." -f $d.Path, $d.LineNumber)
}

# --- write files (idempotent) ------------------------------------------------
$importLine = "import '$importRelPath'"
try {
    Set-Content -Path $importFile -Value $itemBlock -Encoding UTF8
    $nssText = [System.IO.File]::ReadAllText($shellNss)
    if ($nssText -notlike "*$importLine*") {
        Add-Content -Path $shellNss -Value "`r`n$importLine" -Encoding UTF8
        Write-Host "Added import line to $shellNss"
    } else {
        Write-Host "Import line already present in $shellNss"
    }
} catch [System.UnauthorizedAccessException] {
    throw "Access denied writing to '$ShellDir'. Re-run this script from an elevated (Administrator) PowerShell."
}

Write-Host "Wrote $importFile (mode: $Mode)"
Write-Host 'Reload Nilesoft Shell to apply: hold Ctrl and right-click the taskbar or desktop, or restart Windows Explorer.'
```

- [ ] **Step 2: Sandbox test — fresh Nilesoft copy, source mode, idempotency**

Copy the real Nilesoft install to the scratchpad and run against it twice:

```powershell
$sandbox = Join-Path $env:TEMP 'nilesoft-sandbox'
Remove-Item $sandbox -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item 'C:\Program Files\Nilesoft Shell' $sandbox -Recurse
powershell -ExecutionPolicy Bypass -File scripts\add_nilesoft_menu.ps1 -ShellDir $sandbox -Mode source
powershell -ExecutionPolicy Bypass -File scripts\add_nilesoft_menu.ps1 -ShellDir $sandbox -Mode source
```

Expected:
- Run 1: WARNING about the existing manual `Quick Extract` in the copied `shell.nss` (real config has one at ~line 54); `Wrote ...\imports\quick-extract.nss`; `Added import line`.
- Run 2: same warning; `Import line already present`.
- `Select-String -Path "$sandbox\shell.nss" -Pattern 'quick-extract' -SimpleMatch` → exactly **one** match.
- `Get-Content "$sandbox\imports\quick-extract.nss"` → item block with `image=\uE16A` as literal text, `cmd='F:\_BA_Script\QuickExtractSpine\.venv\Scripts\pythonw.exe'`, `args='"F:\_BA_Script\QuickExtractSpine\main.py" @sel(true)'`.

- [ ] **Step 3: Error-path tests**

```powershell
powershell -ExecutionPolicy Bypass -File scripts\add_nilesoft_menu.ps1 -ShellDir "$env:TEMP\definitely-missing"
```
Expected: exits with `Nilesoft Shell not found (no shell.nss)...` error, nothing written.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\add_nilesoft_menu.ps1 -ShellDir $sandbox -Mode installed
```
Expected (app not installed on this machine): `Installed app not found: C:\Users\...\QuickExtractSpineAssets.exe` error.

- [ ] **Step 4: Clean up sandbox and commit**

```powershell
Remove-Item (Join-Path $env:TEMP 'nilesoft-sandbox') -Recurse -Force
```

```bash
git add scripts/add_nilesoft_menu.ps1
git commit -m "feat: add helper script for Nilesoft Shell menu integration"
```

---

### Task 3: README documentation

**Files:**
- Modify: `README.md` (Features bullet ~line 21, Installer section ~line 33, new section after "Errors & notifications")

**Interfaces:**
- Consumes: registry behavior from Task 1 (`Open with → QuickExtractSpineAssets`), script path + parameters from Task 2 (`scripts/add_nilesoft_menu.ps1`, `-ShellDir`, `-Mode installed|source|auto`).

- [ ] **Step 1: Update the Features bullet (line 21)**

Replace:

```markdown
- **Right-click menu** — Installer can register **Quick Extract** on `.bundle` files via Registry (classic menu / Windows 11 "Show more options"; one process per selected file)
```

with:

```markdown
- **Right-click menu** — Installer can register **Quick Extract** on `.bundle` files (classic menu / Windows 11 "Show more options") plus an **Open with → QuickExtractSpineAssets** entry that shows at the top level of the Windows 11 menu; one process per selected file
```

- [ ] **Step 2: Update the Installer steps (line 33-34)**

Replace step 4 of the Installer section:

```markdown
4. Right-click any `.bundle` file → **Quick Extract** (on Windows 11, open **Show more options** if it is not in the short menu).
```

with:

```markdown
4. Right-click any `.bundle` file → **Quick Extract** (on Windows 11 it lives under **Show more options**; the short menu instead offers **Open with → QuickExtractSpineAssets**).
   - Tip: **Shift + right-click** opens the classic menu directly.
   - The app is never set as the default `.bundle` handler — double-click behavior is unchanged.
```

- [ ] **Step 3: Add the Nilesoft Shell section**

Insert after the "Errors & notifications" section (before "Build (CI / local packaging)"):

````markdown
## Nilesoft Shell (advanced, optional)

If you use [Nilesoft Shell](https://nilesoft.org/) to replace the Windows context menu, the registry entries above do not apply — add a native item instead. **Skip this section if you don't already use Nilesoft Shell.**

Automatic (writes `imports\quick-extract.nss` and registers it in `shell.nss`; re-run to update):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\add_nilesoft_menu.ps1
```

Use `-Mode installed` (installed app) or `-Mode source` (this repo's `.venv`) to override auto-detection, and `-ShellDir` if Nilesoft is not in `%ProgramFiles%\Nilesoft Shell`. If the Nilesoft folder is not writable, run from an elevated PowerShell.

Manual — add one of these to your `shell.nss`, then reload (Ctrl + right-click the taskbar, or restart Explorer):

```text
// Installed app (adjust the path if you did not use the default per-user install)
item(title='Quick Extract'
     image=\uE16A
     type='file'
     find='.bundle'
     mode='multi_single'
     cmd='C:\Users\<you>\AppData\Local\QuickExtractSpineAssets\QuickExtractSpineAssets.exe'
     args='@sel(true)')
```

```text
// Run from source (adjust <repo> to your clone; needs `uv sync` first)
item(title='Quick Extract'
     image=\uE16A
     type='file'
     find='.bundle'
     mode='multi_single'
     cmd='<repo>\.venv\Scripts\pythonw.exe'
     args='"<repo>\main.py" @sel(true)')
```
````

- [ ] **Step 4: Update the Project layout block (~line 109)**

Add one line to the tree after `QuickExtractSpineAssets.iss     # Inno Setup script`:

```text
scripts/add_nilesoft_menu.ps1    # Optional Nilesoft Shell menu helper
```

- [ ] **Step 5: Verify rendering and commit**

Check: both `.nss` snippets show `image=\uE16A` as literal text; links resolve; section order is Errors → Nilesoft Shell → Build.

```bash
git add README.md
git commit -m "docs: document Open with entry and Nilesoft Shell integration"
```

---

## Self-Review Notes

- Spec coverage: Change 1 → Task 1; Change 2 → Task 3; Change 3 → Task 2; spec's verification section → Task 1 Step 3 + Task 2 Steps 2-3. ✔
- No placeholders; all code/config content is complete. The `<you>`/`<repo>` tokens in README snippets are intentional reader-facing placeholders, per spec. ✔
- Consistency: script path `scripts/add_nilesoft_menu.ps1`, import file `imports/quick-extract.nss`, and mode names match across Tasks 2-3. ✔
