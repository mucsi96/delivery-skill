#!/bin/bash
# Runs the end-to-end suite image against the running test pod (scripts/pod_up.sh).
# Extra arguments are passed to the suite.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RESULTS_DIR="$PROJECT_DIR/test/results"

mkdir -p "$RESULTS_DIR"
# Host networking reaches the pod on localhost:8150; the host IPC namespace keeps
# browsers from running out of shared memory.
podman run --rm --network host --ipc host \
  -v "$RESULTS_DIR:/results:Z" \
  localhost/my-app-e2e:test "$@"
