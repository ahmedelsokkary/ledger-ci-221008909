#!/usr/bin/env bash
set -uo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
REPORT="$ROOT_DIR/REPORT.md"
phase_number=0
failed=0

{
  printf '# Ledger CI Report\n\n'
  printf 'Repository: Automated Payment Ledger CI Pipeline\n\n'
  printf 'High-value threshold: %s\n\n' "950"
} > "$REPORT"

run_phase() {
  local phase_name="$1"
  shift
  local log_file
  local result
  phase_number=$((phase_number + 1))
  log_file="$(mktemp)"

  if "$@" > "$log_file" 2>&1; then
    result="PASS"
  else
    result="FAIL"
    failed=1
  fi

  printf '### Phase %s — %s\n\n**Result:** %s\n\n' \
    "$phase_number" "$phase_name" "$result" >> "$REPORT"
  if [[ "$result" == "FAIL" ]]; then
    printf 'Check output:\n\n' >> "$REPORT"
    cat "$log_file" >> "$REPORT"
    printf '\n\n' >> "$REPORT"
  fi
  cat "$log_file"
  rm -f "$log_file"
}

check_structure() {
  local required_paths=(
    "README.md"
    "config/ledger.conf"
    "data/batch_1.csv"
    "data/batch_2.csv"
    "data/sample.csv"
    "expected_output.txt"
    "scripts/generate_ledger.sh"
    "scripts/check_ledger.sh"
    ".github/workflows/ledger-ci.yml"
  )
  local required_path
  local missing=0
  for required_path in "${required_paths[@]}"; do
    if [[ ! -f "$ROOT_DIR/$required_path" ]]; then
      printf 'Missing required file: %s\n' "$required_path" >&2
      missing=1
    fi
  done
  return "$missing"
}

check_script_syntax() {
  local script
  for script in "$ROOT_DIR/scripts/generate_ledger.sh" "$ROOT_DIR/scripts/check_ledger.sh"; do
    if ! bash -n "$script"; then
      printf 'Bash syntax check failed: %s\n' "$script" >&2
      return 1
    fi
    printf 'Bash syntax passed: %s\n' "$script"
  done
}

check_secret_patterns() {
  local secret_pattern='(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|(api[_-]?key|password|secret|token)[[:space:]]*[:=][[:space:]]*[A-Za-z0-9_./+=-]{12,}|-----BEGIN (RSA|OPENSSH|EC) PRIVATE KEY-----)'
  local file
  local found=0
  while IFS= read -r -d '' file; do
    if grep -nEi "$secret_pattern" "$file"; then
      printf 'Potential secret pattern found in %s\n' "$file" >&2
      found=1
    fi
  done < <(find "$ROOT_DIR" -type f \
    ! -path "$ROOT_DIR/.git/*" \
    ! -path "$ROOT_DIR/scripts/check_ledger.sh" \
    ! -name "REPORT.md" -print0)
  return "$found"
}

check_csv_files() {
  awk -F, '
    FNR == 1 {
      if ($0 != "TX_ID,CATEGORY,STATUS,AMOUNT") {
        printf "Invalid header in %s\n", FILENAME
        errors++
      }
      next
    }
    NF != 4 {
      printf "Expected four columns in %s at line %d (found %d)\n", FILENAME, FNR, NF
      errors++
      next
    }
    $1 !~ /^TX[0-9]+$/ {
      printf "Invalid transaction ID in %s at line %d\n", FILENAME, FNR
      errors++
    }
    $2 == "" {
      printf "Missing category in %s at line %d\n", FILENAME, FNR
      errors++
    }
    $3 !~ /^(APPROVED|DECLINED|FLAGGED)$/ {
      printf "Invalid status in %s at line %d\n", FILENAME, FNR
      errors++
    }
    $4 !~ /^[0-9]+$/ || $4 < 1 {
      printf "Amount must be a positive integer in %s at line %d\n", FILENAME, FNR
      errors++
    }
    END {
      if (errors > 0) {
        exit 1
      }
      print "All CSV headers and transaction rows are valid."
    }
  ' "$ROOT_DIR/data/batch_1.csv" "$ROOT_DIR/data/batch_2.csv" "$ROOT_DIR/data/sample.csv"
}

check_functional_output() {
  local temp_dir
  local result
  temp_dir="$(mktemp -d)"
  if ! bash "$ROOT_DIR/scripts/generate_ledger.sh" "$temp_dir/actual.txt" "$ROOT_DIR/data/sample.csv"; then
    rm -rf "$temp_dir"
    return 1
  fi
  if diff -u "$ROOT_DIR/expected_output.txt" "$temp_dir/actual.txt"; then
    result=0
  else
    result=1
  fi
  rm -rf "$temp_dir"
  return "$result"
}

run_phase "Repository structure" check_structure || failed=1
run_phase "Bash script syntax" check_script_syntax || failed=1
run_phase "Secret scan" check_secret_patterns || failed=1
run_phase "CSV validation" check_csv_files || failed=1
run_phase "Functional test (diff -u)" check_functional_output || failed=1

if [[ "$failed" -eq 0 ]]; then
  printf '**Overall result:** PASS\n' >> "$REPORT"
  printf 'Ledger CI passed all five phases. Report: %s\n' "$REPORT"
  exit 0
fi

printf '**Overall result:** FAIL\n' >> "$REPORT"
printf 'Ledger CI failed. Review the phase output and %s.\n' "$REPORT" >&2
exit 1
