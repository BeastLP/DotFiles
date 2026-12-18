#!/bin/bash

# ==========================================
# Configuration & Paths
# ==========================================
# Resolves the directory where *this script* is located (regardless of where it's called from)
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$HOME/.config"
STATE_DIR="$CONFIG_DIR/dotfiles-sync"
INDEX_FILE="$STATE_DIR/sync_state"
BACKUP_BASE_DIR="$STATE_DIR/history"
GLOBAL_PKGS_FILE="$DOTFILES_DIR/global_packages.txt"

# Folders in ~/.config that are never offered for syncing and never backed up:
# app profiles and program data (cookies, passwords, login tokens, caches,
# large binaries). They don't belong in a (public) dotfiles repo.
EXCLUDED_DIRS=(
  BraveSoftware chromium google-chrome mozilla
  discord vesktop Vencord Signal Slack Element
  JetBrains Code VSCodium Electron
  gh eduvpn Nextcloud libreoffice opencode
  pulse dconf session
)
MAX_BACKUPS=5     # keep only the newest N backups in $BACKUP_BASE_DIR
LARGE_FILE_MB=50  # refuse to push files bigger than this (GitHub hard limit: 100 MB)

# ==========================================
# Styling & UI Setup (via gum)
# ==========================================
COLOR_PRIMARY="212"
COLOR_SUCCESS="46"
COLOR_WARNING="214"
COLOR_DANGER="196"
COLOR_INFO="39"
COLOR_MUTED="245"

# Check dependencies
if ! command -v gum &>/dev/null; then
  echo "[ERR] 'gum' is missing! (sudo pacman -S gum)"
  exit 1
fi
if ! command -v paru &>/dev/null; then
  echo "[ERR] 'paru' is missing!"
  exit 1
fi
if ! command -v expac &>/dev/null; then
  echo "[ERR] 'expac' is missing! (sudo pacman -S expac)"
  exit 1
fi

print_header() {
  clear
  gum style --border rounded --margin "1 2" --padding "1 4" --border-foreground "$COLOR_PRIMARY" \
    "  DOTFILES ORCHESTRATOR  " " Sync | Configs | Packages " \
    " $(gum style --foreground "$COLOR_MUTED" "Path: $DOTFILES_DIR") "
}

print_msg() { gum style --foreground "$2" " $1"; }

is_excluded() {
  local dir="$1" ex
  [[ "$dir" == *.bak_* ]] && return 0
  for ex in "${EXCLUDED_DIRS[@]}"; do
    [[ "$dir" == "$ex" ]] && return 0
  done
  return 1
}

get_all_dirs() {
  local dirs="" dir
  [ -d "$DOTFILES_DIR" ] && dirs+=$(find "$DOTFILES_DIR" -mindepth 1 -maxdepth 1 -type d ! -name ".git" -exec basename {} \;)
  dirs+=$'\n'
  [ -d "$CONFIG_DIR" ] && dirs+=$(find "$CONFIG_DIR" -mindepth 1 -maxdepth 1 -type d ! -name "dotfiles-sync" -exec basename {} \;)
  echo "$dirs" | tr -d '\r' | sort -u | grep -v '^\s*$' | while IFS= read -r dir; do
    is_excluded "$dir" || echo "$dir"
  done
}

check_dirty_repo() {
  cd "$DOTFILES_DIR" || exit 1
  if [ -n "$(git status --porcelain)" ]; then
    print_msg "[WARN] You have uncommitted changes in the repository!" "$COLOR_WARNING"
    gum confirm "Continue anyway?" || exit 1
  fi
}

# ==========================================
# 1. Config & Symlink Logic
# ==========================================
prune_backups() {
  [ -d "$BACKUP_BASE_DIR" ] || return 0
  local old
  find "$BACKUP_BASE_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort | head -n -"$MAX_BACKUPS" |
    while IFS= read -r old; do
      [ -n "$old" ] && rm -rf -- "${BACKUP_BASE_DIR:?}/$old"
    done
}

# Backs up only the given folders of ~/.config (the ones about to change).
# cp -a keeps symlinks as symlinks, so a rollback restores them exactly.
create_backup() {
  local TIMESTAMP=$(date +%Y%m%d_%H%M%S)
  local BACKUP_PATH="$BACKUP_BASE_DIR/$TIMESTAMP"
  local dir
  mkdir -p "$BACKUP_PATH"

  for dir in "$@"; do
    if [ -e "$CONFIG_DIR/$dir" ] || [ -L "$CONFIG_DIR/$dir" ]; then
      cp -a "$CONFIG_DIR/$dir" "$BACKUP_PATH/"
    fi
  done
  prune_backups
  echo "$BACKUP_PATH"
}

restore_backup() {
  local BACKUP_PATH="$1"
  shift
  local MOVED_INTO_REPO=("$@") dir
  print_msg "[UNDO] Restoring backup..." "$COLOR_WARNING"
  for dir in $(ls -A "$BACKUP_PATH"); do
    rm -rf -- "${CONFIG_DIR:?}/$dir"
    cp -a "$BACKUP_PATH/$dir" "$CONFIG_DIR/"
  done
  # Folders that were moved into the repo during this run are back in
  # ~/.config now, so drop the copy in the repo again.
  for dir in "${MOVED_INTO_REPO[@]}"; do
    [ -e "$BACKUP_PATH/$dir" ] && rm -rf -- "${DOTFILES_DIR:?}/$dir"
  done
  print_msg "[OK] Rollback complete." "$COLOR_SUCCESS"
}

apply_configs() {
  local SELECTED=$(echo "$1" | tr -d '\r')
  local ALL_DIRS=$(get_all_dirs)

  # Plan first: which folders will actually change?
  local TO_CHANGE=() MOVED_INTO_REPO=() dir
  for dir in $ALL_DIRS; do
    local SOURCE_DIR="$DOTFILES_DIR/$dir"
    local TARGET_DIR="$CONFIG_DIR/$dir"
    local LINKED=false
    [ -L "$TARGET_DIR" ] && [ "$(readlink "$TARGET_DIR")" = "$SOURCE_DIR" ] && LINKED=true
    if echo "$SELECTED" | grep -q "^$dir$"; then
      [ "$LINKED" = false ] && TO_CHANGE+=("$dir")
    else
      [ "$LINKED" = true ] && TO_CHANGE+=("$dir")
    fi
  done

  local BACKUP_PATH=""
  if ((${#TO_CHANGE[@]})); then
    print_msg "Backing up folders that will change: ${TO_CHANGE[*]}" "$COLOR_MUTED"
    BACKUP_PATH=$(create_backup "${TO_CHANGE[@]}")
  else
    print_msg "[SKIP] Nothing to change, no backup needed." "$COLOR_MUTED"
  fi
  echo ""

  local CHANGES_MADE=false

  for dir in $ALL_DIRS; do
    local SOURCE_DIR="$DOTFILES_DIR/$dir"
    local TARGET_DIR="$CONFIG_DIR/$dir"

    if echo "$SELECTED" | grep -q "^$dir$"; then
      if [ -L "$TARGET_DIR" ] && [ "$(readlink "$TARGET_DIR")" = "$SOURCE_DIR" ]; then
        print_msg "[SKIP] Already linked: $dir" "$COLOR_MUTED"
      elif [ -d "$TARGET_DIR" ] && [ ! -d "$SOURCE_DIR" ]; then
        print_msg "[+] Adding new folder '$dir' to Git repository..." "$COLOR_PRIMARY"
        mv "$TARGET_DIR" "$SOURCE_DIR"
        ln -s "$SOURCE_DIR" "$TARGET_DIR"
        MOVED_INTO_REPO+=("$dir")
        CHANGES_MADE=true
      else
        print_msg "[LINK] Enabling sync for: $dir" "$COLOR_SUCCESS"
        [ -d "$TARGET_DIR" ] && mv "$TARGET_DIR" "$TARGET_DIR.bak_$(date +%s)"
        ln -s "$SOURCE_DIR" "$TARGET_DIR"
        CHANGES_MADE=true
      fi

      # Execute post-sync hook if available
      if [ -f "$SOURCE_DIR/post-sync.sh" ]; then
        print_msg "[HOOK] Running post-sync hook: $dir" "$COLOR_INFO"
        bash "$SOURCE_DIR/post-sync.sh"
      fi
    else
      if [ -L "$TARGET_DIR" ] && [ "$(readlink "$TARGET_DIR")" = "$SOURCE_DIR" ]; then
        print_msg "[UNLINK] Disconnecting sync for: $dir" "$COLOR_WARNING"
        rm "$TARGET_DIR"
        cp -r "$SOURCE_DIR" "$TARGET_DIR"
        CHANGES_MADE=true
      fi
    fi
  done

  echo ""
  if [ "$CHANGES_MADE" = true ]; then
    if gum confirm "Configs applied! Is everything working properly?"; then
      mkdir -p "$STATE_DIR"
      echo "$SELECTED" | tr '\n' ',' | sed 's/,$//' >"$INDEX_FILE"
      print_msg "[OK] New config state saved." "$COLOR_SUCCESS"
    else
      restore_backup "$BACKUP_PATH" "${MOVED_INTO_REPO[@]}"
    fi
  else
    mkdir -p "$STATE_DIR"
    echo "$SELECTED" | tr '\n' ',' | sed 's/,$//' >"$INDEX_FILE"
    print_msg "[OK] Symlinks unchanged." "$COLOR_SUCCESS"
  fi
}

interactive_configs() {
  local ALL_DIRS=$(get_all_dirs)
  local PREV_SELECTION=""
  [ -f "$INDEX_FILE" ] && PREV_SELECTION=$(cat "$INDEX_FILE" | tr -d '\r')

  gum style --border normal --border-foreground "$COLOR_INFO" --padding "0 2" "Select configs to sync (Type to search)"
  local SELECTED=$(echo "$ALL_DIRS" | gum choose --no-limit --selected="$PREV_SELECTION" --height 15 --cursor-prefix " > " --unselected-prefix "[ ] " --selected-prefix "[x] " --cursor.foreground "$COLOR_PRIMARY" --selected.foreground "$COLOR_SUCCESS")

  [ $? -eq 0 ] && apply_configs "$SELECTED"
}

# ==========================================
# 2. Global Package Logic (paru/pacman)
# ==========================================
apply_global_packages() {
  if [ -f "$GLOBAL_PKGS_FILE" ]; then
    local PKGS=$(cat "$GLOBAL_PKGS_FILE" | tr -d '\r' | tr '\n' ' ')
    local MISSING_PKGS=""

    for pkg in $PKGS; do
      if ! pacman -Qq "$pkg" &>/dev/null; then
        MISSING_PKGS="$MISSING_PKGS $pkg"
      fi
    done

    if [ -n "$MISSING_PKGS" ]; then
      print_msg "[PKG] Installing missing global packages:$MISSING_PKGS" "$COLOR_INFO"
      paru -S --needed $MISSING_PKGS || print_msg "[ERR] Global package installation failed!" "$COLOR_WARNING"
    else
      print_msg "[SKIP] All global packages are already installed." "$COLOR_MUTED"
    fi
  fi
}

interactive_packages() {
  local SORT_MODE=$(gum choose \
    "🔤 Alphabetical (Default)" \
    "📅 By Date (Newest first)" \
    "💾 By Size (Largest first)" \
    --header "How should the packages be sorted?" --height 6 --cursor.foreground "$COLOR_PRIMARY")

  [ $? -ne 0 ] && return

  print_msg "Loading and sorting packages..." "$COLOR_MUTED"

  local INSTALLED_PKGS
  case "$SORT_MODE" in
  "📅 By Date (Newest first)")
    INSTALLED_PKGS=$(expac "%t %n" $(paru -Qqe) | sort -nr | awk '{print $2}')
    ;;
  "💾 By Size (Largest first)")
    INSTALLED_PKGS=$(expac "%m %n" $(paru -Qqe) | sort -nr | awk '{print $2}')
    ;;
  *)
    INSTALLED_PKGS=$(paru -Qqe | sort)
    ;;
  esac

  if [ -f "$GLOBAL_PKGS_FILE" ]; then
    INSTALLED_PKGS=$(echo -e "$INSTALLED_PKGS\n$(cat "$GLOBAL_PKGS_FILE" | tr -d '\r')" | awk '!seen[$0]++' | grep -v '^\s*$')
  fi

  local PREV_PKGS=""
  [ -f "$GLOBAL_PKGS_FILE" ] && PREV_PKGS=$(cat "$GLOBAL_PKGS_FILE" | tr -d '\r' | tr '\n' ',')

  clear
  gum style --border normal --border-foreground "$COLOR_INFO" --padding "0 2" "Select packages to sync (Type to search)"

  local SELECTED_PKGS=$(echo "$INSTALLED_PKGS" | gum choose --no-limit --selected="${PREV_PKGS%,}" --height 20 --cursor-prefix " > " --unselected-prefix "[ ] " --selected-prefix "[x] " --cursor.foreground "$COLOR_PRIMARY" --selected.foreground "$COLOR_SUCCESS")

  if [ $? -eq 0 ]; then
    echo "$SELECTED_PKGS" >"$GLOBAL_PKGS_FILE"
    print_msg "[OK] Global package list saved." "$COLOR_SUCCESS"
    echo ""
    apply_global_packages
  fi
}

# ==========================================
# 3. Git Logic
# ==========================================
pull_configs() {
  print_msg "[DOWN] Pulling updates..." "$COLOR_INFO"
  cd "$DOTFILES_DIR" && git pull
  print_msg "[OK] Git pull successful." "$COLOR_SUCCESS"
}

push_configs() {
  cd "$DOTFILES_DIR" || return

  # Redundancy Check 1: Are there any local changes to push?
  if [ -z "$(git status --porcelain)" ]; then
    print_msg "[SKIP] No local changes found to push." "$COLOR_MUTED"
    return
  fi

  # Redundancy Check 2: Does the user have push permissions / a writable remote?
  # Tests via --dry-run whether the remote accepts pushes (skips if cloned read-only via HTTPS)
  local REMOTE_URL=$(git config --get remote.origin.url)
  if [[ "$REMOTE_URL" == https://* ]] && ! git push --dry-run origin HEAD &>/dev/null; then
    print_msg "[SKIP] Read-only repository (external clone). Skipping git push." "$COLOR_MUTED"
    return
  fi

  echo ""
  if gum confirm "You have uncommitted changes. Push now?"; then
    local COMMIT_MSG=$(gum input --placeholder "Commit message..." --value "Update configs & packages")
    if [ -n "$COMMIT_MSG" ]; then
      git add -A

      # Safety net: never commit huge files (GitHub rejects > 100 MB, and big
      # files in a dotfiles repo are almost always program data by mistake).
      local LARGE=() f
      while IFS= read -r -d '' f; do
        [ -f "$f" ] && [ "$(stat -c %s -- "$f")" -gt $((LARGE_FILE_MB * 1024 * 1024)) ] && LARGE+=("$f")
      done < <(git diff --cached --name-only -z --diff-filter=AM)
      if ((${#LARGE[@]})); then
        git reset -q
        print_msg "[ERR] Push aborted: files larger than ${LARGE_FILE_MB} MB:" "$COLOR_DANGER"
        printf '     %s\n' "${LARGE[@]}"
        print_msg "Add them to .gitignore (or remove them) and try again." "$COLOR_WARNING"
        return
      fi

      print_msg "[UP] Pushing to GitHub..." "$COLOR_INFO"
      if git commit -m "$COMMIT_MSG" && git push; then
        print_msg "[OK] Pushed successfully!" "$COLOR_SUCCESS"
      else
        print_msg "[ERR] Commit or push failed. Check the output above." "$COLOR_DANGER"
      fi
    fi
  fi
}

# ==========================================
# Argument Handler & Main Loop
# ==========================================
if [[ "$1" == "--sync" ]]; then
  pull_configs
  apply_global_packages
  [ -f "$INDEX_FILE" ] && apply_configs "$(cat "$INDEX_FILE" | tr ',' '\n')" || interactive_configs
  push_configs
  exit 0
fi

while true; do
  print_header
  ACTION=$(gum choose \
    "> 📁 Manage Config Folders (Symlinks)" \
    "> 📦 Manage System Packages (paru/pacman)" \
    "> ⬇️  Download Updates (Git Pull)" \
    "> ⬆️  Upload Changes (Git Push)" \
    "> 🚀 Auto-Sync (Pull -> Apply -> Push)" \
    "> ❌ Exit" \
    --height 9 --cursor.foreground "$COLOR_PRIMARY")

  case "$ACTION" in
  "> 📁 Manage Config Folders (Symlinks)")
    interactive_configs
    echo ""
    gum confirm "Back to menu?" || exit 0
    ;;
  "> 📦 Manage System Packages (paru/pacman)")
    interactive_packages
    echo ""
    gum confirm "Back to menu?" || exit 0
    ;;
  "> ⬇️  Download Updates (Git Pull)")
    pull_configs
    echo ""
    gum confirm "Back to menu?" || exit 0
    ;;
  "> ⬆️  Upload Changes (Git Push)")
    push_configs
    echo ""
    gum confirm "Back to menu?" || exit 0
    ;;
  "> 🚀 Auto-Sync (Pull -> Apply -> Push)")
    pull_configs
    apply_global_packages
    [ -f "$INDEX_FILE" ] && apply_configs "$(cat "$INDEX_FILE" | tr ',' '\n')" || interactive_configs
    push_configs
    echo ""
    gum confirm "Back to menu?" || exit 0
    ;;
  "> ❌ Exit")
    clear
    exit 0
    ;;
  esac
done
