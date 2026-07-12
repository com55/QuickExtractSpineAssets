# Open With + Nilesoft Shell integration — Design

Date: 2026-07-12
Status: approved in conversation (pending final spec review)

## Goal

Give users faster access to Quick Extract on Windows 11 without the sparse-package/COM machinery:

1. Show **QuickExtractSpineAssets in the "Open with" submenu** for `.bundle` files (top level of the Windows 11 modern context menu) — registered by the installer, per-user, no admin.
2. Provide an **optional, advanced-user path for Nilesoft Shell users**: documented snippets (installed-exe and run-from-source variants) plus a helper script that adds the menu item to the Nilesoft config automatically.

## Non-goals

- Do **not** make the app the default handler for `.bundle` (double-click behavior unchanged).
- No sparse MSIX package / `IExplorerCommand` DLL (rejected: needs code signing cert or admin; may revisit later).
- The installer does **not** touch Nilesoft Shell config; the helper script is standalone and opt-in.

## Change 1 — Installer: "Open with" registration (`QuickExtractSpineAssets.iss`)

Add to the existing `[Registry]` section under the existing `contextmenu` task (one checkbox covers classic verb + Open with). All keys `HKA` (= HKCU under `PrivilegesRequired=lowest`), removed on uninstall via `uninsdeletekey`:

```
Software\Classes\Applications\QuickExtractSpineAssets.exe
    FriendlyAppName        = "QuickExtractSpineAssets"
    DefaultIcon (default)  = "{app}\QuickExtractSpineAssets.exe,0"
    SupportedTypes         : value ".bundle" (empty string data)
    shell\open\command     = """{app}\QuickExtractSpineAssets.exe"" ""%1"""

Software\Classes\.bundle\OpenWithList\QuickExtractSpineAssets.exe   (empty key)
```

Notes:
- `.bundle` default value is never written → no file association is claimed.
- `uninsdeletekey` on the `Applications\...` root key and the `OpenWithList\...` key; do **not** delete `.bundle` itself (`uninsdeletekeyifempty` on `.bundle\OpenWithList` only if needed — keep to the two keys we own).
- Multi-select via Open with launches one process per file, matching the existing `MultiSelectModel=Single` behavior.

## Change 2 — README

Rework the right-click part of Features/Usage:

- Installer section: mention the new **Open with → QuickExtractSpineAssets** entry (visible at the top level of the Windows 11 menu) alongside the existing classic-menu verb.
- Tip: **Shift + right-click** opens the classic menu directly (shows "Quick Extract" without "Show more options").
- New section **"Nilesoft Shell (advanced, optional)"**, clearly framed as for users who already use Nilesoft Shell:
  - Manual snippet, installed-exe variant (paths baked, user replaces if non-default):

    ```
    item(title='Quick Extract'
         image=\uE16A
         type='file'
         find='.bundle'
         mode='multi_single'
         cmd='C:\Users\<you>\AppData\Local\QuickExtractSpineAssets\QuickExtractSpineAssets.exe'
         args='@sel(true)')
    ```

  - Manual snippet, run-from-source variant (mirrors the user's proven config):

    ```
    item(title='Quick Extract'
         image=\uE16A
         type='file'
         find='.bundle'
         mode='multi_single'
         cmd='<repo>\.venv\Scripts\pythonw.exe'
         args='"<repo>\main.py" @sel(true)')
    ```

  - Pointer to the helper script (Change 3) as the automated alternative, plus how to reload Nilesoft (Ctrl + right-click on taskbar/desktop, or restart Explorer).

## Change 3 — Helper script: `scripts/add_nilesoft_menu.ps1`

PowerShell 5.1-compatible script that installs the Quick Extract item into Nilesoft Shell config. Standalone, opt-in, referenced from README.

Behavior:
1. **Locate Nilesoft**: `-ShellDir <path>` param; default probes `%ProgramFiles%\Nilesoft Shell` and `%ProgramFiles(x86)%\Nilesoft Shell`. Error with clear message if `shell.nss` not found.
2. **Pick command target** via `-Mode installed|source|auto` (default `auto`):
   - `installed`: `%LOCALAPPDATA%\QuickExtractSpineAssets\QuickExtractSpineAssets.exe` (must exist)
   - `source`: `<repo>\.venv\Scripts\pythonw.exe` + `<repo>\main.py`, repo root = script's parent directory's parent (script lives in `scripts/`); both must exist
   - `auto`: installed if the exe exists, else source, else error.
   Absolute paths are baked into the generated config (no env-var expansion needed in Nilesoft).
3. **Write** `imports\quick-extract.nss` inside the Nilesoft dir containing one `item(...)` block (same shape as the README snippets; overwrite = update).
4. **Register import**: append `import 'imports/quick-extract.nss'` to `shell.nss` if that line is not already present (idempotent; insert before the trailing bottom `menu(...)` block is not required — a plain append is fine since top-level position only affects menu order).
5. **Duplicate guard**: if `shell.nss` (or its imports other than ours) already contains a `Quick Extract` item, warn that a duplicate menu entry will appear and point at the file/line; still proceed.
6. **Permissions**: attempt writes directly; on access-denied, exit with a message to re-run from an elevated PowerShell (no self-elevation magic).
7. Finish by printing reload instructions (Ctrl + right-click on taskbar, or restart Explorer).

## Verification

1. **Open with**: apply the Change-1 registry keys manually on this machine (HKCU, throwaway), right-click a `.bundle` → confirm "Open with → QuickExtractSpineAssets" appears and launches correctly; then delete the keys. (Nilesoft Shell must be paused/exited to see the native menu.)
2. **Script**: run `add_nilesoft_menu.ps1 -ShellDir <temp copy of the Nilesoft dir>` to sandbox-test file edits (import line added once across repeat runs; duplicate warning fires because the real config has a manual Quick Extract item). Optionally do a live run in source mode after the user removes their manual block.
3. **Installer**: compile `.iss` locally with ISCC if available; otherwise rely on CI.
