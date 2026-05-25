#!/usr/bin/env bash
# cleanup_adobe.sh
# Remove Adobe Creative Cloud and all Adobe apps from macOS,
# EXCEPT Acrobat / Acrobat Reader.
#
# Project: https://github.com/thenatewhitaker/Ad0be-Cleanup
# License: Apache-2.0 (see LICENSE)
#
# USE AT YOUR OWN RISK. This script permanently deletes files.
# Always run without --execute first to review what would be removed.

set -o pipefail

usage() {
  cat <<'EOF'
Remove Adobe Creative Cloud and all Adobe apps from macOS,
EXCEPT Acrobat / Acrobat Reader.

Usage:
  ./cleanup_adobe.sh              Dry-run; prints what would be removed (default).
  ./cleanup_adobe.sh --execute    Actually remove files (will prompt for sudo).
  ./cleanup_adobe.sh --execute -y Skip the confirmation prompt.
  ./cleanup_adobe.sh --help       Show this help.

What it does:
  1. Quits running Adobe processes (skips Acrobat).
  2. Runs Adobe's official Creative Cloud uninstaller if present.
  3. Removes Adobe apps from /Applications (skips Acrobat / Reader).
  4. Removes Adobe support files, caches, preferences, logs, receipts,
     LaunchAgents/Daemons, and font helpers (skips Acrobat-related items).
  5. Reports (but does NOT modify) /etc/hosts entries that mention Adobe.
EOF
}

# macOS only — paths and tools (pkgutil, launchctl, etc.) are platform-specific.
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This script only runs on macOS." >&2
  exit 1
fi

DRY_RUN=1
ASSUME_YES=0
for arg in "$@"; do
  case "$arg" in
    --execute|--run|-x) DRY_RUN=0 ;;
    -y|--yes)           ASSUME_YES=1 ;;
    -n|--dry-run)       DRY_RUN=1 ;;
    -h|--help)          usage; exit 0 ;;
    *)
      echo "Unknown arg: $arg" >&2
      echo "Try '$0 --help' for usage." >&2
      exit 2 ;;
  esac
done

# --- Acrobat preservation -----------------------------------------------------
# Anything whose path matches this regex (case-insensitive) is NEVER touched.
KEEP_REGEX='[Aa]crobat|[Aa]dobe ?Reader|com\.adobe\.Acrobat|com\.adobe\.Reader|com\.adobe\.ARM|AdobeAcrobat|AcroCef|ARMDC|Adobe PDF'

is_protected() {
  [[ "$1" =~ $KEEP_REGEX ]]
}

# --- Helpers ------------------------------------------------------------------
log()  { printf '%s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }

run_rm() {
  local path="$1"
  if is_protected "$path"; then
    log "  KEEP (Acrobat): $path"
    return
  fi
  if [[ ! -e "$path" && ! -L "$path" ]]; then
    return
  fi
  if (( DRY_RUN )); then
    log "  would remove: $path"
  else
    log "  removing:     $path"
    sudo rm -rf -- "$path" 2>/dev/null || rm -rf -- "$path" 2>/dev/null || warn "could not remove $path"
  fi
}

# Expand a glob safely (no match -> nothing).
remove_glob() {
  local pattern="$1"
  shopt -s nullglob dotglob
  # shellcheck disable=SC2206
  local matches=( $pattern )
  shopt -u nullglob dotglob
  local p
  for p in "${matches[@]}"; do
    [[ -z "$p" ]] && continue
    run_rm "$p"
  done
}

# --- Banner -------------------------------------------------------------------
log "============================================================"
log " Adobe cleanup (preserving Acrobat / Acrobat Reader)"
log " Mode: $([[ $DRY_RUN -eq 1 ]] && echo 'DRY RUN (no changes)' || echo 'EXECUTE (will delete files)')"
log "============================================================"

if (( DRY_RUN == 0 )) && (( ASSUME_YES == 0 )); then
  read -r -p "This will permanently delete Adobe data on this Mac. Continue? [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || { log "Aborted."; exit 1; }
fi

if (( DRY_RUN == 0 )); then
  log "Requesting sudo (some Adobe files live in /Library)..."
  sudo -v || { warn "sudo failed; system-level files may remain."; }
fi

# --- 1. Quit running Adobe processes ------------------------------------------
log ""
log "[1/8] Quitting running Adobe processes..."
while IFS= read -r pid; do
  [[ -z "$pid" ]] && continue
  pname=$(ps -p "$pid" -o comm= 2>/dev/null || true)
  if is_protected "$pname"; then
    log "  KEEP (Acrobat): pid=$pid $pname"
    continue
  fi
  if (( DRY_RUN )); then
    log "  would kill: pid=$pid $pname"
  else
    log "  killing:    pid=$pid $pname"
    kill "$pid" 2>/dev/null || sudo kill -9 "$pid" 2>/dev/null || true
  fi
done < <(pgrep -fi 'adobe|creative ?cloud|CCXProcess|CCLibrary|CoreSync|AdobeIPCBroker|AGSService|AGMService|Adobe Desktop Service|Adobe Installer' 2>/dev/null || true)

# --- 2. Run Adobe's official Creative Cloud uninstaller, if present -----------
log ""
log "[2/8] Adobe Creative Cloud uninstaller..."
CC_UNINSTALLER="/Applications/Utilities/Adobe Creative Cloud/Utils/Creative Cloud Uninstaller.app"
if [[ -d "$CC_UNINSTALLER" ]]; then
  if (( DRY_RUN )); then
    log "  would run:    open -W \"$CC_UNINSTALLER\""
  else
    log "  running:      $CC_UNINSTALLER"
    log "  (follow the prompts in the uninstaller window, then close it)"
    open -W "$CC_UNINSTALLER" || warn "uninstaller did not exit cleanly"
  fi
else
  log "  not present (skipping)"
fi

# --- 3. /Applications --------------------------------------------------------
log ""
log "[3/8] Removing Adobe applications from /Applications..."
while IFS= read -r app; do
  [[ -z "$app" ]] && continue
  run_rm "$app"
done < <(find /Applications -maxdepth 2 -iname 'Adobe*' -prune 2>/dev/null; \
         find /Applications -maxdepth 2 -iname '*Creative Cloud*' -prune 2>/dev/null)

# Also catch the Utilities/Adobe* folder
remove_glob "/Applications/Utilities/Adobe*"
remove_glob "/Applications/Utilities/Creative Cloud*"

# --- 4. Application Support, Caches, Preferences, Logs (user + system) -------
log ""
log "[4/8] Removing Adobe support files, caches, preferences, logs..."
for base in \
  "$HOME/Library/Application Support/Adobe" \
  "/Library/Application Support/Adobe" \
  "$HOME/Library/Application Support/CrashReporter/Adobe"* \
  "$HOME/Library/Caches/com.adobe."* \
  "/Library/Caches/com.adobe."* \
  "$HOME/Library/Caches/Adobe"* \
  "/Library/Caches/Adobe"* \
  "$HOME/Library/Logs/Adobe"* \
  "/Library/Logs/Adobe"* \
  "$HOME/Library/Logs/CreativeCloud"* \
  "$HOME/Library/Preferences/com.adobe."* \
  "/Library/Preferences/com.adobe."* \
  "$HOME/Library/Preferences/Adobe"* \
  "$HOME/Library/Saved Application State/com.adobe."* \
  "$HOME/Library/Containers/com.adobe."* \
  "$HOME/Library/Group Containers/"*adobe* \
  "$HOME/Library/HTTPStorages/com.adobe."* \
  "$HOME/Library/WebKit/com.adobe."* \
  "$HOME/Documents/Adobe" \
  "/Library/Internet Plug-Ins/AdobeAAMDetect.plugin" \
  "/Library/Internet Plug-Ins/AdobePDFViewer.plugin" \
  "/Library/Internet Plug-Ins/AdobePDFViewerNPAPI.plugin" \
  "/Library/ScriptingAdditions/Adobe Unit Types.osax" \
  ; do
  if [[ -e "$base" || -L "$base" ]]; then
    run_rm "$base"
  fi
done

# Glob-based sweeps (these expand into multiple paths)
for pattern in \
  "$HOME/Library/Preferences/com.adobe.*" \
  "/Library/Preferences/com.adobe.*" \
  "$HOME/Library/Caches/com.adobe.*" \
  "/Library/Caches/com.adobe.*" \
  "$HOME/Library/Containers/com.adobe.*" \
  "$HOME/Library/Saved Application State/com.adobe.*" \
  "$HOME/Library/HTTPStorages/com.adobe.*" \
  "$HOME/Library/WebKit/com.adobe.*" \
  ; do
  remove_glob "$pattern"
done

# --- 5. LaunchAgents / LaunchDaemons -----------------------------------------
log ""
log "[5/8] Removing Adobe LaunchAgents / LaunchDaemons..."
for d in \
  "/Library/LaunchAgents" \
  "/Library/LaunchDaemons" \
  "$HOME/Library/LaunchAgents" \
  ; do
  [[ -d "$d" ]] || continue
  while IFS= read -r plist; do
    [[ -z "$plist" ]] && continue
    if is_protected "$plist"; then
      log "  KEEP (Acrobat): $plist"
      continue
    fi
    if (( DRY_RUN == 0 )); then
      label=$(basename "$plist" .plist)
      sudo launchctl bootout "system/$label" 2>/dev/null || \
        launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    fi
    run_rm "$plist"
  done < <(find "$d" -maxdepth 1 -iname 'com.adobe.*' 2>/dev/null; \
           find "$d" -maxdepth 1 -iname '*adobe*' 2>/dev/null)
done

# --- 6. Receipts -------------------------------------------------------------
log ""
log "[6/8] Removing Adobe installer receipts..."
while IFS= read -r pkg; do
  [[ -z "$pkg" ]] && continue
  if is_protected "$pkg"; then
    log "  KEEP (Acrobat): $pkg"
    continue
  fi
  if (( DRY_RUN )); then
    log "  would forget: $pkg"
  else
    log "  forgetting:   $pkg"
    sudo pkgutil --forget "$pkg" >/dev/null 2>&1 || true
  fi
done < <(pkgutil --pkgs 2>/dev/null | grep -iE 'adobe|creativecloud' || true)

remove_glob "/private/var/db/receipts/com.adobe.*"

# --- 7. Adobe fonts installed system-wide ------------------------------------
log ""
log "[7/8] Removing Adobe-installed font helpers..."
for p in \
  "/Library/Application Support/Adobe/CoreSync" \
  "$HOME/Library/Application Support/Adobe/CoreSync" \
  "/Library/Application Support/Adobe/Fonts" \
  "$HOME/Library/Application Support/Adobe/Fonts" \
  ; do
  [[ -e "$p" ]] && run_rm "$p"
done

# --- 8. /etc/hosts entries Adobe activation blockers may have added ----------
log ""
log "[8/8] Checking /etc/hosts for Adobe-blocking entries..."
if grep -qiE 'adobe' /etc/hosts 2>/dev/null; then
  log "  Found Adobe entries in /etc/hosts. Review manually with:  sudo nano /etc/hosts"
  grep -niE 'adobe' /etc/hosts | sed 's/^/    /'
else
  log "  clean."
fi

# --- Done --------------------------------------------------------------------
log ""
log "============================================================"
if (( DRY_RUN )); then
  log " DRY RUN complete. No files were changed."
  log " Re-run with --execute to actually delete everything above."
else
  log " Adobe cleanup finished."
  log " Reboot recommended so any in-memory Adobe daemons fully unload."
fi
log "============================================================"
