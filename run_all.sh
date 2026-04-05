#!/usr/bin/env bash
set -eEuo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$ROOT_DIR/logs"
LOG_FILE="$LOG_DIR/run.log"
mkdir -p "$LOG_DIR"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG_FILE"
}

die() {
  log "ERROR: $*"
  exit 1
}

run_script() {
  local s="$1"
  [[ -x "$s" ]] || die "Script not executable: $s"
  log "Running: $s"
  if "$s" >>"$LOG_FILE" 2>&1; then
    log "OK: $s"
  else
    log "ERROR: Failed: $s"
    exit 1
  fi
}

# ===== Clean mode =====
if [[ "${1:-}" == "--clean" ]]; then
  log "Cleaning processed outputs..."
  chmod -R u+w "$ROOT_DIR/processed" 2>/dev/null || true
  rm -rf "$ROOT_DIR/processed"
  log "Clean done."
  exit 0
fi

# ===== Normal run =====
run_script "$ROOT_DIR/scripts/extract_info.sh"
run_script "$ROOT_DIR/scripts/split_and_process.sh"
run_script "$ROOT_DIR/scripts/merge_results.sh"

log "All steps completed."
