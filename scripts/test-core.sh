#!/bin/sh
# Unit tests for the platform-independent route and calculator logic (macOS or Linux).
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/Sources/LocusCore" "$TMP/Tests/LocusCoreTests"
for f in Support/SavedRoute Support/RouteRepository Support/GPXDocument Engine/RecordingCore Engine/ReplayPlan \
         Calculator/CalcNumber Calculator/CalculatorExpression Calculator/CalculatorModel \
         Calculator/NotesEvaluator Calculator/UnitConversion; do
  cp "$ROOT/Locus/$f.swift" "$TMP/Sources/LocusCore/"
done
cp "$ROOT"/Tests/*.swift "$TMP/Tests/LocusCoreTests/"
cat > "$TMP/Package.swift" <<'PKG'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "LocusCore", platforms: [.macOS(.v13)], targets: [
    .target(name: "LocusCore"),
    .testTarget(name: "LocusCoreTests", dependencies: ["LocusCore"]),
])
PKG
cd "$TMP" && swift test
