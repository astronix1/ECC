#!/usr/bin/env bash
set -euo pipefail

# Run OpenLane RTL-to-GDSII flow using Docker (SkyWater sky130A PDK)
# Outputs GDSII to openlane/runs/<tag>/results/final/gds/ecc_top.gds

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OPENLANE_IMAGE="${OPENLANE_IMAGE:-efabless/openlane:2023.07.19}"

if ! command -v docker >/dev/null 2>&1; then
    echo "ERROR: Docker is required to run OpenLane locally."
    exit 1
fi

echo "Running OpenLane RTL-to-GDSII flow for ecc_top..."
docker run --rm \
    -v "${PROJECT_DIR}:/work" \
    -w /work \
    "${OPENLANE_IMAGE}" \
    flow.tcl -design /work/openlane -tag ecc_run -overwrite

echo "GDSII generated under openlane/runs/ecc_run/results/final/gds/ecc_top.gds"
