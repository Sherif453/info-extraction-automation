#!/usr/bin/env bash
set -eEuo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_FILE="$ROOT_DIR/logs/split_and_process.log"
mkdir -p "$ROOT_DIR/logs"
source "$ROOT_DIR/scripts/_common.sh"

require_file "$ROOT_DIR/full_name.txt"
require_file "$ROOT_DIR/raw/text/transcript.txt"
mkdir -p "$ROOT_DIR/processed/split"

NAME="$(tr -d '\r' < "$ROOT_DIR/full_name.txt")"
IN="$ROOT_DIR/raw/text/transcript.txt"
OUTDIR="$ROOT_DIR/processed/split"
COUNTS="$OUTDIR/semester_course_counts.tsv"

# Semester header like: "First Semester / 2024-2025"
SEM_RE='(First|Second|Summer)[[:space:]]+Semester[[:space:]]*/[[:space:]]*[0-9]{4}-[0-9]{4}'
CODE_RE='[A-Z]{3}[0-9]{4}'

log "Splitting transcript by semester (2-column aware)..."
rm -f "$OUTDIR"/*_courses.txt "$OUTDIR"/*_course_codes.txt "$COUNTS" 2>/dev/null || true

awk -v outdir="$OUTDIR" -v name="$NAME" -v sem_re="$SEM_RE" '
function sanitize(s){
  gsub(/\r$/, "", s)
  gsub(/^[[:space:]]+/, "", s)
  gsub(/[[:space:]]*\/[[:space:]]*/, "_", s)
  gsub(/[^A-Za-z0-9]+/, "_", s)
  gsub(/^_+|_+$/, "", s)
  return s
}
function open_semester(sem,   file){
  if (sem=="") return ""
  file = outdir "/" sanitize(sem) "_courses.txt"
  if (!(file in opened)) {
    opened[file]=1
    print "Name: " name > file
    print "Semester: " sem >> file
    print "----------------------------------------" >> file
  }
  return file
}
function split_two_cols(s,   m, gapStart, gapLen, left, right){
  # Find a wide gap of spaces (>=8). That usually separates the 2 columns.
  if (match(s, /[ ]{8,}/)) {
    gapStart = RSTART
    gapLen   = RLENGTH
    left  = substr(s, 1, gapStart-1)
    right = substr(s, gapStart+gapLen)
    return left "\n" right
  }
  # fallback: split at fixed position if no big gap found
  left  = substr(s, 1, 95)
  right = substr(s, 96)
  return left "\n" right
}
function trim(s){
  gsub(/\r$/, "", s)
  sub(/^[[:space:]]+/, "", s)
  sub(/[[:space:]]+$/, "", s)
  return s
}

BEGIN{
  left_sem=""; right_sem="";
  left_file=""; right_file="";
}

{
  line=$0
  gsub(/\r$/, "", line)

  # Detect if this line contains 1 or 2 semester headers
  tmp=line
  n=0
  while (match(tmp, sem_re)) {
    sem[++n] = substr(tmp, RSTART, RLENGTH)
    tmp = substr(tmp, RSTART+RLENGTH)
    if (n==2) break
  }

  if (n>=1) {
    left_sem = sem[1]
    right_sem = (n>=2 ? sem[2] : "")
    left_file  = open_semester(left_sem)
    right_file = open_semester(right_sem)
    next
  }

  # If we have both semesters active, split the row into two columns
  if (left_file!="" && right_file!="") {
    parts = split_two_cols(line)
    split(parts, arr, "\n")
    L = trim(arr[1])
    R = trim(arr[2])
    if (L!="") print L >> left_file
    if (R!="") print R >> right_file
    next
  }

  # If only one semester active, write everything to it
  if (left_file!="") {
    t = trim(line)
    if (t!="") print t >> left_file
  }
}
' "$IN"

log "Extracting course codes + counts..."
: > "$COUNTS"

shopt -s nullglob
course_files=("$OUTDIR"/*_courses.txt)
shopt -u nullglob

if [[ ${#course_files[@]} -eq 0 ]]; then
  die "No *_courses.txt files created in $OUTDIR"
fi

for f in "${course_files[@]}"; do
  base="$(basename "$f" _courses.txt)"
  codes="$OUTDIR/${base}_course_codes.txt"

  # grep may return 1 if none found; don't fail.
  grep -Eo "$CODE_RE" "$f" | sort -u > "$codes" || true

  c="$(wc -l < "$codes" | tr -d ' ')"
  printf "%s\t%s\n" "$base" "$c" >> "$COUNTS"
  log "Semester=$base courses=$c"
done

log "Wrote: $COUNTS"
log "Done: processed/split/"
