#!/usr/bin/env bash
LOG_FILE="$(cd "$(dirname "$0")/.." && pwd)/logs/system_monitor.log"
mkdir -p "$(dirname "$LOG_FILE")"

CPU=$(top -bn1 | grep "Cpu(s)" | awk '{print $2}')
RAM=$(free -m | awk '/Mem:/ {print $3 "/" $2 " MB"}')

echo "$(date) | CPU: ${CPU}% | RAM: $RAM" >> "$LOG_FILE"
