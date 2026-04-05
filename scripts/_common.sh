set -eEuo pipefail

timestamp(){ date '+%Y-%m-%d %H:%M:%S'; }
log(){ printf "[%s] %s\n" "$(timestamp)" "$*" | tee -a "$LOG_FILE" >&2; }
die(){ log "ERROR: $*"; exit 1; }
require_file(){ [[ -f "$1" ]] || die "Missing required file: $1"; }
require_dir(){ [[ -d "$1" ]] || die "Missing required directory: $1"; }
