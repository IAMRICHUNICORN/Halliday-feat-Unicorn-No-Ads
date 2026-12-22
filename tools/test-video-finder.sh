#!/bin/bash
set -euo pipefail
node "$(cd "$(dirname "$0")" && pwd)/tests/test_video_finder.js"
