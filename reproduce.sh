#!/bin/bash
# macOS, Xcode Command Line Tools. Run from repository root. No external packages.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p output results .build
analysis_run() {
  for job in compare verify axes control; do
    clang++ -std=c++17 -Wall -O3 "model/$job.cpp" -o ".build/$job"
  done
  .build/compare | tee results/summary.txt
  .build/verify | tee results/verify.txt
  .build/axes
  .build/control
}
voice_run() {
  swiftc -O film/Sound.swift -o .build/sound
  .build/sound | tee .build/audio.log
  cp .build/timeline.tsv results/timeline.tsv
  cp .build/audio.log results/voice-check.txt
}
film_run() {
  swiftc -O film/main.swift film/Rig.swift -o .build/film
  .build/film
  .build/film --render | tee .build/render.log
  swiftc -O film/Mux.swift -o .build/mux
  .build/mux | tee .build/mux.log
}
guide_run() {
  swiftc -O model/Explorer.swift film/Rig.swift -o .build/explorer
  .build/explorer
}
validate_run() {
  swiftc -O film/Check.swift -o .build/check
  .build/check | tee results/movie-check.txt
  if [ -x '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' ]; then
    bash model/check-view.sh | tee results/guide-check.txt
  fi
}
case "${1:-all}" in
  all) analysis_run; voice_run; film_run; guide_run; validate_run ;;
  model) analysis_run ;;
  sound) voice_run ;;
  movie) film_run ;;
  guide) guide_run ;;
  check) validate_run ;;
  *) echo 'Usage: bash reproduce.sh [all|model|sound|movie|guide|check]' >&2; exit 2;;
esac
