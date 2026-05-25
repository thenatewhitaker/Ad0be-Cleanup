# Ad0be-Cleanup

A single bash script that fully removes Adobe Creative Cloud and every Adobe app
from macOS — while **preserving Acrobat and Acrobat Reader**.

Adobe's own uninstallers routinely leave behind helpers, daemons, caches,
preferences, receipts, and login items that keep nagging long after Creative
Cloud is "gone." This script sweeps them out.

> [!WARNING]
> This script permanently deletes files. **Always run it in dry-run mode
> first** (the default) and read the output before passing `--execute`.
> Use at your own risk — the author is not responsible for data loss.

## Features

- **Dry-run by default** — prints exactly what *would* be removed; no changes
  are made until you pass `--execute`.
- **Preserves Acrobat / Acrobat Reader.** A path-based allowlist skips any
  file, process, plist, or receipt whose name matches Acrobat, Adobe Reader,
  `com.adobe.Acrobat`, `com.adobe.ARM`, `AcroCef`, etc.
- **Confirmation prompt** before any destructive action (skip with `-y`).
- **Reports but does not modify `/etc/hosts`** — activation-blocker entries
  are flagged for you to review manually.
- **Runs Adobe's official Creative Cloud uninstaller first**, if present, so
  Adobe gets a chance to do its own cleanup before the brute-force sweep.
- No network calls. No telemetry. Pure bash + standard macOS tools.

## Requirements

- macOS (the script checks `uname` and exits on anything else).
- `bash` (the system `/usr/bin/env bash` is fine — macOS ships bash 3.2).
- `sudo` access for files under `/Library` and `/Applications`.

## Usage

```sh
# 1. Clone or download this repo, then make the script executable:
chmod +x cleanup_adobe.sh

# 2. Dry-run first. Read the output. Seriously.
./cleanup_adobe.sh

# 3. When you're satisfied, actually remove everything:
./cleanup_adobe.sh --execute

# 4. (Optional) skip the confirmation prompt:
./cleanup_adobe.sh --execute -y
```

After `--execute` finishes, a reboot is recommended so any in-memory Adobe
daemons fully unload.

### Flags

| Flag | Effect |
| --- | --- |
| *(none)* | Dry-run. Prints what would be removed. **Default.** |
| `--execute`, `--run`, `-x` | Actually delete files. |
| `-y`, `--yes` | Skip the "are you sure?" prompt. |
| `-n`, `--dry-run` | Explicit dry-run (same as no flags). |
| `-h`, `--help` | Show usage. |

## What gets removed

- Running Adobe processes (Creative Cloud, CCXProcess, CoreSync, AGSService,
  AdobeIPCBroker, Adobe Desktop Service, installers, etc.).
- Adobe apps under `/Applications` and `/Applications/Utilities`.
- Adobe support directories under both `~/Library` and `/Library`:
  Application Support, Caches, Preferences, Logs, Containers, Group
  Containers, Saved Application State, HTTPStorages, WebKit storage.
- Adobe LaunchAgents and LaunchDaemons (also unloaded via `launchctl bootout`).
- Adobe `pkgutil` installer receipts and `/private/var/db/receipts/com.adobe.*`.
- Adobe font sync helpers (CoreSync, Fonts).
- Browser plugins: `AdobeAAMDetect`, `AdobePDFViewer`, `AdobePDFViewerNPAPI`.

## What gets preserved

Anything matching this case-insensitive pattern is **never** touched:

```
Acrobat | Adobe Reader | com.adobe.Acrobat | com.adobe.Reader |
com.adobe.ARM | AdobeAcrobat | AcroCef | ARMDC | Adobe PDF
```

That covers Acrobat Pro, Acrobat Reader, the Adobe Reader updater (ARM /
ARMDC), the Acrobat helper process (AcroCef), the PDF print/preview plumbing,
and their preference/receipt domains.

## Safety notes

- **Dry-run output is your contract.** If a path you care about appears in the
  dry-run, it *will* be deleted on `--execute`. Read the list.
- The script never edits `/etc/hosts`. If host-file activation blockers exist,
  they're printed for you to inspect with `sudo nano /etc/hosts`.
- The Acrobat allowlist is path-substring based. If you have a custom app
  whose name happens to contain "Acrobat", it will also be preserved.
- All `rm` calls go through a single helper that re-checks the allowlist
  before deleting.

## Contributing

Issues and PRs welcome. If you find an Adobe artifact this script misses
(or — worse — find that it removes something it shouldn't), please open an
issue with the path and the macOS / Creative Cloud version where you saw it.

## License

[Apache License 2.0](LICENSE).
