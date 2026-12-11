# Automated Payment Ledger CI Pipeline

Repository for the Automated Payment Ledger Continuous Integration assignment.

- Maintainer ID: 221008909
- High-value transaction threshold: $950 (amounts strictly greater than the threshold are high-value)

## Repository layout

- config/ledger.conf: assignment-specific threshold
- data/batch_1.csv, data/batch_2.csv: transaction batches
- data/sample.csv: five-row functional-test sample
- scripts/generate_ledger.sh: builds a deterministic summary from CSV input
- scripts/check_ledger.sh: runs the five CI checks and writes REPORT.md
- expected_output.txt: expected summary used by the functional test
- .github/workflows/ledger-ci.yml: GitHub Actions workflow and required job

Every CSV has the header TX_ID,CATEGORY,STATUS,AMOUNT. Allowed statuses are APPROVED, DECLINED, and FLAGGED; amounts must be positive integers.

## Run locally

From the repository root:

    bash scripts/generate_ledger.sh /tmp/ledger-output.txt data/sample.csv
    diff -u expected_output.txt /tmp/ledger-output.txt
    bash scripts/check_ledger.sh

The CI check validates repository structure, Bash syntax, likely secret patterns, CSV rows, and generated output. GitHub Actions uploads REPORT.md as the payment-ledger-report artifact, including when a check fails.

## Branch protection demonstration

The main branch requires a pull request and a passing ledger-ci-gate check. PR #1 adds the pipeline. PR #2 demonstrates a failed check with a clearly fake credential marker and an invalid CSV row, then passes after both are removed.
