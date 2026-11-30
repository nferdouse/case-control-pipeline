#!/usr/bin/env bash
set -Eeuo pipefail
if [[ $# -ne 1 ]]; then echo "Usage: bash run_pipeline.sh INPUT.csv" >&2; exit 2; fi
INPUT="$1"; ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; cd "$ROOT"
[[ -f "$INPUT" ]] || { echo "Input CSV not found: $INPUT" >&2; exit 1; }
[[ "${INPUT##*.}" == "csv" ]] || { echo "Input must have .csv extension" >&2; exit 1; }
mkdir -p work results; rm -rf results/* work/*
exec > >(tee results/pipeline.log) 2>&1
echo "[1/3] Python cleaning and validation"
python3 scripts/clean_data.py "$INPUT" work/cleaned_case_control.csv results/data_quality_report.txt
echo "[2/3] R analysis"
Rscript scripts/analyse_case_control.R work/cleaned_case_control.csv results
echo "[3/3] Complete: $ROOT/results"
