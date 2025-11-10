#!/usr/bin/env bash
set -euo pipefail


# backup.sh - smart backup tool
# Usage:
# ./backup.sh [--dry-run] <source-folder>
# ./backup.sh --restore <backup-file> --to <target-folder>
# ./backup.sh --list
#
# Reads settings from backup.config in same folder (or uses defaults)


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/backup.config"
LOCK_FILE="/tmp/backup.lock"


# Defaults
BACKUP_DESTINATION="${SCRIPT_DIR}/backups"
EXCLUDE_PATTERNS=".git,node_modules,.cache"
DAILY_KEEP=7
WEEKLY_KEEP=4
MONTHLY_KEEP=3
EMAIL_ADDRESS=""
LOGFILE=""
DRY_RUN=0

#!/usr/bin/env bash
set -euo pipefail


# backup.sh - smart backup tool
# Usage:
# ./backup.sh [--dry-run] <source-folder>
# ./backup.sh --restore <backup-file> --to <target-folder>
# ./backup.sh --list
#
# Reads settings from backup.config in same folder (or uses defaults)


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/backup.config"
LOCK_FILE="/tmp/backup.lock"


# Defaults
BACKUP_DESTINATION="${SCRIPT_DIR}/backups"
EXCLUDE_PATTERNS=".git,node_modules,.cache"
DAILY_KEEP=7
WEEKLY_KEEP=4
MONTHLY_KEEP=3
EMAIL_ADDRESS=""
LOGFILE=""
DRY_RUN=0
if [ -e "$LOCK_FILE" ]; then
echo "Another backup process appears to be running (lock file $LOCK_FILE exists). Exiting." >&2
exit 1
fi
echo "$$" > "$LOCK_FILE"
}


release_lock() {
rm -f "$LOCK_FILE"
}


ensure_dest() {
if [ "$DRY_RUN" -eq 1 ]; then
echo "DRY RUN: Would create destination $BACKUP_DESTINATION"
else
mkdir -p "$BACKUP_DESTINATION"
fi
}


check_space() {
# Ensure at least 100MB free by default; configurable later if desired
local needed_mb=100
local avail_kb; avail_kb=$(df --output=avail -k "$BACKUP_DESTINATION" | tail -1)
local avail_mb=$((avail_kb/1024))
if [ "$avail_mb" -lt "$needed_mb" ]; then
log "ERROR" "Not enough disk space in $BACKUP_DESTINATION (available ${avail_mb}MB, need ${needed_mb}MB)"
return 1
fi
return 0
}


create_backup() {
local src="$1"
if [ ! -d "$src" ]; then
log "ERROR" "Source folder not found: $src"
echo "Error: Source folder not found"
release_lock
exit 3
fi


local ts; ts=$(date '+%Y-%m-%d-%H%M')
local base="backup-${ts}"
local archive="${BACKUP_DESTINATION}/${base}.tar.gz"
local checksum_file="${archive}.sha256"


# Build tar exclude args
IFS=',' read -r -a excl <<< "$EXCLUDE_PATTERNS"
local tar_excludes=()
for p in "${excl[@]}"; do
p_trimmed=$(echo "$p" | xargs)
[ -z "$p_trimmed" ] && continue
tar_excludes+=(--exclude="${p_trimmed}")
done


if [ "$DRY_RUN" -eq 1 ]; then
log "DRY" "Would create backup of $src to $archive with excludes: ${EXCLUDE_PATTERNS}"
return 0
fi


log "INFO" "Starting backup of $src to $archive"


# Create temporary file first
local tmp_archive="${archive}.partial"
if tar -czf "$tmp_archive" -C "$(dirname "$src")" "$(basename "$src")" "${tar_excludes[@]}"; then
# move into place
mv "$tmp_archive" "$archive"
log "SUCCESS" "Backup created: $(basename "$archive")"
else
log "ERROR" "Failed to create tar archive"
rm -f "$tmp_archive"
release_lock
exit 4
fi


# checksum
if sha256sum "$archive" > "$checksum_file"; then
log "INFO" "Checksum saved: $(basename "$checksum_file")"
else
log "ERROR" "Failed to create checksum"
release_lock
exit 5
fi


# verification
if verify_backup "$archive" "$checksum_file"; then
log "SUCCESS" "Verification passed for $(basename "$archive")"
# Now delete files not marked in keep
for b in "${backups[@]}"; do
if [ -z "${keep[$b]:-}" ]; then
if [ "$DRY_RUN" -eq 1 ]; then
log "DRY" "Would delete old backup: $(basename "$b")"
else
rm -f "$b" "${b}.sha256" 2>/dev/null || true
log "INFO" "Deleted old backup: $(basename "$b")"
fi
fi
done
}


# --- CLI parsing ---
if [ "$#" -eq 0 ]; then
echo "Usage: $0 [--dry-run] <source-folder> (or --restore, --list)"
exit 1
fi


# handle flags
if [ "$1" = "--dry-run" ]; then
DRY_RUN=1
shift
fi


read_config
ensure_dest


# set LOGFILE now that BACKUP_DESTINATION is known
LOGFILE="${BACKUP_DESTINATION}/backup.log"


trap 'release_lock' EXIT
acquire_lock


case "$1" in
--list)
list_backups
release_lock
exit 0
;;
--restore)
if [ "$#" -lt 3 ]; then
echo "Usage: $0 --restore <archive> --to <target>"
release_lock
exit 1
fi
archive="$2"
if [ "$3" != "--to" ]; then
echo "Usage: $0 --restore <archive> --to <target>"
release_lock
exit 1
fi
target="$4"
restore_backup "$archive" "$target"
release_lock
exit 0
;;
*)
SOURCE="$1"
create_backup "$SOURCE"
release_lock
exit 0
;;
esac