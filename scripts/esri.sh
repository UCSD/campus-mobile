#!/usr/bin/env bash
# Run this script to fix argcis sdk build issues
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir/.."

flutter clean
dart run arcgis_maps install
flutter pub cache repair
flutter pub get
