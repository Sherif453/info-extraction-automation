#!/usr/bin/env bash
set -eEuo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_FILE="$ROOT_DIR/logs/merge_results.log"
mkdir -p "$ROOT_DIR/logs"
source "$ROOT_DIR/scripts/_common.sh"

require_dir  "$ROOT_DIR/processed/split"
require_file "$ROOT_DIR/processed/split/semester_course_counts.tsv"
require_file "$ROOT_DIR/raw/text/transcript.txt"

OUTDIR="$ROOT_DIR/processed/merged"
mkdir -p "$OUTDIR"

FINAL="$OUTDIR/final_transcript_summary.txt"
REMAINING="$OUTDIR/Remaining_Courses"

TRANSCRIPT_TXT="$ROOT_DIR/raw/text/transcript.txt"
PLAN_TXT="$ROOT_DIR/raw/text/course_plan.txt"
COURSE_RE='[A-Z]{3}[0-9]{4}'

log "Sorting semester files..."

tmp_list="$(mktemp)"
shopt -s nullglob
for f in "$ROOT_DIR/processed/split/"*_courses.txt; do
  base="$(basename "$f" _courses.txt)"  # e.g. First_Semester_2024_2025

  sem_type="$(echo "$base" | cut -d'_' -f1)"   # First / Second / Summer
  year="$(echo "$base" | grep -Eo '[0-9]{4}_[0-9]{4}' | head -n1 | cut -d'_' -f1)"

  sem_ord=9
  case "$sem_type" in
    First)  sem_ord=1 ;;
    Second) sem_ord=2 ;;
    Summer) sem_ord=3 ;;
  esac

  printf '%s%01d\t%s\n' "$year" "$sem_ord" "$base" >> "$tmp_list"
done
shopt -u nullglob

mapfile -t ordered_bases < <(LC_ALL=C sort -t$'\t' -k1,1 "$tmp_list" | cut -f2)
rm -f "$tmp_list"

[[ ${#ordered_bases[@]} -gt 0 ]] || die "No *_courses.txt files found in processed/split"

log "Writing final_transcript_summary.txt..."
: > "$FINAL"

title_from_transcript() {
  local code="$1"
  local line title
  line="$(grep -m1 -E "\\b${code}\\b" "$TRANSCRIPT_TXT" | tr -d '\r' || true)"
  if [[ -z "$line" ]]; then
    echo "(title not found)"
    return
  fi

  # Remove everything up to code, then cut at the first credit number
  title="$(echo "$line" | sed -E "s/.*\\b${code}\\b[[:space:]]+//; s/[[:space:]]+[0-9]+(\\.[0-9]+)?[[:space:]].*//")"
  title="$(echo "$title" | sed -E 's/[[:space:]]+/ /g; s/^[[:space:]]+|[[:space:]]+$//g')"
  [[ -n "$title" ]] || title="(title not found)"
  echo "$title"
}

title_from_plan() {
  local code="$1"
  local line title

  [[ -s "$PLAN_TXT" ]] || { echo "(title not found in course_plan.txt)"; return; }

  # Expect lines like: CCS3002 Numerical Methods
  # Use ^ to avoid matching code inside another word; allow leading spaces.
  line="$(grep -m1 -E "^[[:space:]]*${code}[[:space:]]+" "$PLAN_TXT" | tr -d '\r' || true)"
  if [[ -z "$line" ]]; then
    echo "(title not found in course_plan.txt)"
    return
  fi

  title="$(echo "$line" | sed -E "s/^[[:space:]]*${code}[[:space:]]+//")"
  title="$(echo "$title" | sed -E 's/[[:space:]]+/ /g; s/^[[:space:]]+|[[:space:]]+$//g')"
  [[ -n "$title" ]] || title="(title not found in course_plan.txt)"
  echo "$title"
}

for base in "${ordered_bases[@]}"; do
  courses_file="$ROOT_DIR/processed/split/${base}_courses.txt"
  codes_file="$ROOT_DIR/processed/split/${base}_course_codes.txt"

  require_file "$courses_file"
  require_file "$codes_file"

  sem_line="$(grep -m1 '^Semester:' "$courses_file" | tr -d '\r' || true)"
  sem_name="${sem_line#Semester: }"
  [[ -n "${sem_name:-}" ]] || sem_name="$base"

  printf '%s\n' "============================================================" >> "$FINAL"
  printf '%s\n' "SEMESTER: $sem_name" >> "$FINAL"
  printf '%s\n' "============================================================" >> "$FINAL"

  # Keep the header from split file
  head -n 3 "$courses_file" >> "$FINAL"

  while read -r code; do
    [[ -n "$code" ]] || continue
    t="$(title_from_transcript "$code")"
    printf '%-8s  %s\n' "$code" "$t" >> "$FINAL"
  done < "$codes_file"

  printf '\n' >> "$FINAL"
done

# Final summary numbers must match split counts
total="$(awk '{s+=$2} END{print s+0}' "$ROOT_DIR/processed/split/semester_course_counts.tsv")"
sems="$(awk 'END{print NR+0}' "$ROOT_DIR/processed/split/semester_course_counts.tsv")"
avg="0.00"
if [[ "$sems" -gt 0 ]]; then
  avg="$(awk -v s="$total" -v n="$sems" 'BEGIN{printf "%.2f", (n>0 ? s/n : 0)}')"
fi

printf '%s\n' "==================== FINAL SUMMARY ====================" >> "$FINAL"
printf '%s\n' "Total number of courses: $total" >> "$FINAL"
printf '%s\n' "Number of semesters: $sems" >> "$FINAL"
printf '%s\n' "Average courses per semester: $avg" >> "$FINAL"

log "Creating Remaining_Courses..."
: > "$REMAINING"
printf '%s\n' "CourseCode      CourseTitle" >> "$REMAINING"
printf '%s\n' "----------------------------------------" >> "$REMAINING"

if [[ ! -s "$PLAN_TXT" ]]; then
  printf '%s\n' "NOTE: course_plan.txt is empty/unreadable. Remaining courses cannot be computed yet." >> "$REMAINING"
  log "WARN: course_plan.txt empty/unreadable."
else
  required_tmp="$(mktemp)"
  LC_ALL=C grep -Eo "$COURSE_RE" "$PLAN_TXT" | sort -u > "$required_tmp" || true

  if [[ ! -s "$required_tmp" ]]; then
    printf '%s\n' "NOTE: No course codes were extracted from course_plan.txt. Remaining courses cannot be computed yet." >> "$REMAINING"
    log "WARN: No course codes extracted from course_plan.txt."
  else
    completed_tmp="$(mktemp)"
    cat "$ROOT_DIR/processed/split/"*_course_codes.txt | tr -d '\r' | LC_ALL=C sort -u > "$completed_tmp"

    remaining_tmp="$(mktemp)"
    comm -23 "$required_tmp" "$completed_tmp" > "$remaining_tmp" || true

    if [[ ! -s "$remaining_tmp" ]]; then
      printf '%s\n' "NOTE: No remaining courses detected." >> "$REMAINING"
    else
      while read -r code; do
        [[ -n "$code" ]] || continue
        t="$(title_from_plan "$code")"
        printf '%-12s  %s\n' "$code" "$t" >> "$REMAINING"
      done < "$remaining_tmp"
    fi

    rm -f "$completed_tmp" "$remaining_tmp"
  fi

  rm -f "$required_tmp"
fi

lines="$(wc -l < "$REMAINING" | tr -d ' ')"
if [[ "$lines" -le 2 ]]; then
  printf '%s\n' "NOTE: Remaining courses list is empty (course plan unreadable OR no remaining courses detected)." >> "$REMAINING"
fi

log "Done: processed/merged/"
