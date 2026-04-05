#!/usr/bin/env bash
set -eEuo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_FILE="$ROOT_DIR/logs/extract_info.log"
mkdir -p "$ROOT_DIR/logs"
source "$ROOT_DIR/scripts/_common.sh"

require_file "$ROOT_DIR/full_name.txt"
require_file "$ROOT_DIR/registration_number.txt"
require_file "$ROOT_DIR/course_plan_map.tsv"
require_file "$ROOT_DIR/raw/pdf/transcript.pdf"
require_file "$ROOT_DIR/raw/pdf/course_plan.pdf"         # required name (placeholder)
require_dir  "$ROOT_DIR/raw/pdf/course_plans"

command -v pdftotext >/dev/null 2>&1 || die "pdftotext missing (install poppler-utils)"

TRANSCRIPT_PDF="$ROOT_DIR/raw/pdf/transcript.pdf"
TRANSCRIPT_TXT="$ROOT_DIR/raw/text/transcript.txt"

SELECTED_PLAN_TXT="$ROOT_DIR/raw/text/course_plan.txt"    # may be manual; don't overwrite if already good
EXAM_PLAN_PDF="$ROOT_DIR/raw/pdf/course_plan.pdf"         # overwritten by selected plan

REPORT="$ROOT_DIR/processed/reports/student_info.txt"
COURSE_RE='[A-Z]{3}[0-9]{4}'

mkdir -p "$ROOT_DIR/raw/text" "$ROOT_DIR/processed/reports"

log "Converting transcript.pdf -> raw/text/transcript.txt"
pdftotext -layout "$TRANSCRIPT_PDF" "$TRANSCRIPT_TXT"
[[ -s "$TRANSCRIPT_TXT" ]] || die "transcript.txt is empty/not created"

# ===== Extract Major/Department =====
MAJOR_LINE="$(grep -i -m1 '^Department' "$TRANSCRIPT_TXT" | tr -d '\r' || true)"
MAJOR_RAW="$(echo "$MAJOR_LINE" | sed -E 's/^Department[[:space:]]*:[[:space:]]*//I')"
[[ -n "$MAJOR_RAW" ]] || die "Could not extract Department from transcript"

MAJOR_EN="$(printf "%s" "$MAJOR_RAW" | awk -F'//' '{print $1}')"
MAJOR_CLEAN="$(printf "%s" "$MAJOR_EN" \
  | tr -cd '[:print:]\n' \
  | sed -E 's/[[:space:]]+/ /g; s/^ +| +$//g')"

[[ -n "$MAJOR_CLEAN" ]] || die "Major became empty after cleaning"
log "Detected Major='$MAJOR_CLEAN'"

# ===== Extract Credits Completed =====
CREDITS="$(awk '
function abs(x){ return x<0 ? -x : x }
{
  line=$0
  n=0
  while (match(line, /[0-9]+(\.[0-9]+)?/)) {
    nums[++n]=substr(line, RSTART, RLENGTH)
    line=substr(line, RSTART+RLENGTH)
  }
  if (n>=4) {
    n1=nums[1]+0; n2=nums[2]+0; n3=nums[3]+0; n4=nums[4]+0;
    if (abs(n1-n3) < 0.01 && n4 <= 4.0 && n2 > n1) {
      last=n1
    }
  }
}
END{
  if (last!="") printf "%.1f\n", last
}
' "$TRANSCRIPT_TXT")"

[[ -n "$CREDITS" ]] || die "Could not extract Credits Completed from totals lines"
log "Credits Completed='$CREDITS'"

# ===== Choose correct plan PDF based on major =====
major_key="$(echo "$MAJOR_CLEAN" \
  | tr '[:upper:]' '[:lower:]' \
  | sed -E 's/[[:space:]]+/_/g; s/[^a-z0-9_]+//g; s/_+/_/g; s/^_+|_+$//g')"

log "Computed major_key='$major_key'"

selected_plan="$(awk -v k="$major_key" '
  $0 ~ /^[[:space:]]*#/ {next}
  NF>=2 {
    key=$1; file=$2;
    if (tolower(key)==tolower(k)) { print file; exit }
  }
' "$ROOT_DIR/course_plan_map.tsv" || true)"

[[ -n "$selected_plan" ]] || die "No mapping found for major_key='$major_key' in course_plan_map.tsv"

selected_path="$ROOT_DIR/raw/pdf/course_plans/$selected_plan"
[[ -f "$selected_path" ]] || die "Mapped plan PDF not found: $selected_path"

log "Selected plan PDF: $selected_plan"
cp -f "$selected_path" "$EXAM_PLAN_PDF"
log "Copied selected plan -> raw/pdf/course_plan.pdf (exam-required name)"

# ===== Create/keep course_plan.txt safely =====
existing_codes=0
if [[ -s "$SELECTED_PLAN_TXT" ]]; then
  existing_codes="$(grep -Eo "$COURSE_RE" "$SELECTED_PLAN_TXT" | wc -l | tr -d ' ')"
fi

if [[ "$existing_codes" -gt 0 ]]; then
  log "Keeping existing raw/text/course_plan.txt (already contains $existing_codes course codes; likely manual/OCR-fixed)."
else
  log "Generating raw/text/course_plan.txt from PDF (no usable codes detected in existing file)."
  pdftotext -layout "$EXAM_PLAN_PDF" "$SELECTED_PLAN_TXT"
  # normalize CRLF if any
  sed -i 's/\r$//' "$SELECTED_PLAN_TXT" 2>/dev/null || true
fi

NAME="$(tr -d '\r' < "$ROOT_DIR/full_name.txt")"
REGNO="$(tr -d ' \t\r\n' < "$ROOT_DIR/registration_number.txt")"

cat > "$REPORT" <<OUT
Name: $NAME
Registration Number: $REGNO
Major: $MAJOR_CLEAN
Credits Completed: $CREDITS
OUT

log "Created processed/reports/student_info.txt"
