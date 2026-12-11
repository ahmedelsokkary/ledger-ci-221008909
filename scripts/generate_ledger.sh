#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
output_path="$ROOT_DIR/ledger_output.txt"
if (($# > 0)); then
  output_path="$1"
  shift
fi
if (($# == 0)); then
  set -- "$ROOT_DIR/data/sample.csv"
fi
if [[ "$output_path" != /* ]]; then
  output_path="$ROOT_DIR/$output_path"
fi

for input_file in "$@"; do
  if [[ ! -r "$input_file" ]]; then
    printf 'Input file is not readable: %s\n' "$input_file" >&2
    exit 2
  fi
done

source "$ROOT_DIR/config/ledger.conf"
if [[ ! "$HIGH_VALUE_LIMIT" =~ ^[0-9]+$ ]]; then
  printf 'HIGH_VALUE_LIMIT must be a non-negative integer.\n' >&2
  exit 2
fi

awk -F, -v limit="$HIGH_VALUE_LIMIT" '
  FNR == 1 {
    if ($0 != "TX_ID,CATEGORY,STATUS,AMOUNT") {
      printf "Invalid CSV header in %s\n", FILENAME > "/dev/stderr"
      invalid = 1
    }
    next
  }
  NF != 4 {
    printf "Expected four columns in %s at line %d\n", FILENAME, FNR > "/dev/stderr"
    invalid = 1
    next
  }
  $1 !~ /^TX[0-9]+$/ || $2 == "" ||
  $3 !~ /^(APPROVED|DECLINED|FLAGGED)$/ ||
  $4 !~ /^[0-9]+$/ || $4 < 1 {
    printf "Invalid transaction in %s at line %d\n", FILENAME, FNR > "/dev/stderr"
    invalid = 1
    next
  }
  {
    total++
    counts[$3]++
    if (($4 + 0) > limit) {
      high_count++
      high_rows[high_count] = $1 "," $2 "," $3 "," $4 ",HIGH"
    }
  }
  END {
    if (invalid) {
      exit 1
    }
    print "PAYMENT LEDGER SUMMARY"
    print "High-value limit: " limit
    print "Total transactions: " total
    print "APPROVED: " counts["APPROVED"] + 0
    print "DECLINED: " counts["DECLINED"] + 0
    print "FLAGGED: " counts["FLAGGED"] + 0
    print "High-value transactions: " high_count + 0
    for (i = 1; i <= high_count; i++) {
      print high_rows[i]
    }
  }
' "$@" > "$output_path"

printf 'Ledger written to %s\n' "$output_path"
