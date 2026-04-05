# Operating Systems Final Lab Exam — Linux Automation Project

## Student Info

- **Student Name:** Sherif Hany Ibrahim Mohamed Hassan Kamar
- **Registration Number:** 232000439
- **Major (detected from transcript):** Computer Science
- **Credits Completed (detected from transcript):** 62.0

---

## System Requirements

This project is implemented using **Bash + standard Linux CLI tools**.

### Required tools/packages

- bash
- grep, awk, sed
- cut, sort, uniq, wc
- pdftotext (Poppler / poppler-utils)
- tar, chmod, find

---

## How to Run

### 1) Run the full pipeline

From inside `linux_exam_232000439/`:

```bash
./run_all.sh
```

This runs the scripts in order and logs actions to `logs/run.log`.

### 2) Check outputs

After running, outputs are generated under `processed/`:

- `processed/reports/student_info.txt`
- `processed/split/*_courses.txt`
- `processed/split/*_course_codes.txt`
- `processed/split/semester_course_counts.tsv`
- `processed/merged/final_transcript_summary.txt`
- `processed/merged/Remaining_Courses`

### 3) Clean generated outputs (keep inputs)

```bash
./run_all.sh --clean
```

Expected behavior:

- Removes: `processed/`
- Does **NOT** remove: `raw/` or original PDF inputs

---

## Script Overview

### `run_all.sh`

- Master automation script.
- Executes the workflow in this order:

  1. `scripts/extract_info.sh`
  2. `scripts/split_and_process.sh`
  3. `scripts/merge_results.sh`
- Supports `--clean`
- Logs to: `logs/run.log`

### `scripts/_common.sh`

- Shared helper functions (logging, validation, error handling).

### `scripts/extract_info.sh`

- Converts:

  - `raw/pdf/transcript.pdf` → `raw/text/transcript.txt`
  - Selected course plan PDF → `raw/pdf/course_plan.pdf` (exam-required name)
  - `raw/pdf/course_plan.pdf` → `raw/text/course_plan.txt`
- Extracts from transcript:

  - Major (Department)
  - Credits Completed (final cumulative total)
- **TA Feature:** Selects the correct course plan automatically using
  `course_plan_map.tsv`.
- Writes: `processed/reports/student_info.txt`

### `scripts/split_and_process.sh`

- Splits `raw/text/transcript.txt` into one file per semester under
  `processed/split/`
- Generates:

  - `*_courses.txt` (header + semester content)
  - `*_course_codes.txt` (unique course codes per semester)
  - `semester_course_counts.tsv` (counts per semester)

### `scripts/merge_results.sh`

- Merges semester outputs into:

  - `processed/merged/final_transcript_summary.txt`
  - Orders semesters correctly (by year then First/Second/Summer)
  - Includes final summary totals
- Creates:

  - `processed/merged/Remaining_Courses`
  - If course plan text is unreadable, adds a clear NOTE message.

---

## Permissions & Submission Archive

### Required permissions used

- Directories: `700`
- Scripts: `700`
- Output files: `400`

### Create the submission archive

From inside `linux_exam_232000439/`:

```bash
REGNO="$(tr -d ' \t\r\n' < registration_number.txt)"
tar -czf "submission_${REGNO}.tar.gz" \
  --exclude='logs/*.log' \
  --exclude='*.log' \
  --exclude='*~' \
  --exclude='*.tmp' \
  --exclude='*.swp' \
  .
```

---

## Known Limitations / Notes

1. **Course plan PDFs may be scanned/unreadable by `pdftotext`**.

   - In that case, `Remaining_Courses` cannot be computed and will contain a
     NOTE message.
2. Remaining-courses matching depends on course codes formatted like `AAA1234`
   (3 letters + 4 digits).
3. Transcript parsing assumes semester headers contain:

   - `First Semester / YYYY-YYYY`, `Second Semester / YYYY-YYYY`, or
     `Summer Semester / YYYY-YYYY`.
