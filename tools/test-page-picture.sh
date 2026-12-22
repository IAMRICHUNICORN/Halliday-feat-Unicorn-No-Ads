#!/bin/bash
set -euo pipefail
python3 "$(cd "$(dirname "$0")" && pwd)/tests/test_page_picture.py"
