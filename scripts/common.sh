#!/bin/bash
# Shared settings for the PyeCloud desktop scripts (Kaggle and Colab).
set -u

PYE_DIR="/usr/local/share/pyecloud"
LOG_DIR="/tmp/pyecloud"
mkdir -p "$LOG_DIR"

# Where desktop output goes (reports, screenshots, recordings).
if [ -n "${PYECLOUD_OUT_DIR:-}" ]; then
    OUT_DIR="$PYECLOUD_OUT_DIR"
elif [ -d /kaggle/working ]; then
    OUT_DIR="/kaggle/working"
elif [ -d /content ]; then
    OUT_DIR="/content"
else
    OUT_DIR="$HOME"
fi

# The folder the Files app opens.
if [ -d /kaggle/working ]; then
    WORK_DIR="/kaggle/working"
elif [ -d /content ]; then
    WORK_DIR="/content"
else
    WORK_DIR="$HOME"
fi
