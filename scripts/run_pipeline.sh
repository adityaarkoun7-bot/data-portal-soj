#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/home/vboxuser/data-portal-soj"
WEB_DATA="$PROJECT_DIR/web/data"
LOG_FILE="$PROJECT_DIR/logs/pipeline.log"

mkdir -p "$PROJECT_DIR/logs" "$WEB_DATA"
cd "$PROJECT_DIR"

echo "================================" >> "$LOG_FILE"
echo "Pipeline started: $(date)" >> "$LOG_FILE"

bash "$PROJECT_DIR/scripts/data_engineer_pipeline.sh" >> "$LOG_FILE" 2>&1

if [[ -d "$PROJECT_DIR/data/latest/processed" ]]; then
    cp -L "$PROJECT_DIR/data/latest/processed/air_quality_latest.csv" "$WEB_DATA/air_quality.csv"
    cp -L "$PROJECT_DIR/data/latest/processed/web_access_latest.csv" "$WEB_DATA/web_access.csv"
    cp -L "$PROJECT_DIR/data/latest/processed/summary_latest.csv" "$WEB_DATA/summary.csv"
    chmod -R o+rX "$WEB_DATA"
    echo "CSV updated successfully" >> "$LOG_FILE"
else
    echo "Processed directory not found" >> "$LOG_FILE"
fi

echo "Pipeline finished: $(date)" >> "$LOG_FILE"

