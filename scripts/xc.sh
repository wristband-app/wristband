#!/usr/bin/env bash
# Local build/test helper. One xcodebuild at a time, one simulator, incremental builds.
# Usage (from the repo root):
#   scripts/xc.sh build              compile app + test targets (Debug, no simulator boot)
#   scripts/xc.sh test [Suite ...]   unit tests; no args = all of wristbandTests
#   scripts/xc.sh retest [Suite ...] rerun without rebuilding (only when no code changed)
#   scripts/xc.sh release            Release build for the device SDK (what ships), no signing
#   scripts/xc.sh ui                 UI launch smoke test (only when asked, or for launch/navigation changes)
#   scripts/xc.sh dest               print the simulator destination
#   scripts/xc.sh stop               shut down simulators (end of session)
# Full logs: $XC_LOG_DIR (default $TMPDIR/wristband-xc/<checkout>). Exit status is xcodebuild's.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# xcode-select may point at the Command Line Tools, which have no simctl or iOS SDK.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p 2>/dev/null)" != *Xcode*.app* ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

PROJECT=wristband/wristband.xcodeproj
SCHEME=wristband
LOG_DIR="${XC_LOG_DIR:-${TMPDIR:-/tmp}/wristband-xc/$(basename "$PWD")}"  # per checkout
mkdir -p "$LOG_DIR"

# -parallel-testing-enabled NO: no cloned simulators. Swift Testing still runs tests
#   in parallel inside the one test process.
# COMPILER_INDEX_STORE_ENABLE=NO: skip index-while-building; only Xcode's editor uses it.
COMMON=(-project "$PROJECT" -scheme "$SCHEME" COMPILER_INDEX_STORE_ENABLE=NO)
TEST_FLAGS=(-parallel-testing-enabled NO)

dest() {
  # Prefer an already-booted iOS 26.4+ simulator, then any iPhone, so we never boot a second one.
  local d
  d=$(xcrun simctl list devices available -j | python3 -I -c "
import json,sys,re
d=json.load(sys.stdin)
c=[]
for rt,devs in d['devices'].items():
    m=re.fullmatch(r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)-(\d+)(?:-\d+)?',rt)
    if not m or (int(m.group(1)),int(m.group(2)))<(26,4):
        continue
    c+=[v for v in devs if v['isAvailable']]
c.sort(key=lambda v:(v['state']!='Booted','iPhone' not in v['name']))
print('platform=iOS Simulator,id='+c[0]['udid'] if c else '')
") || return $?
  if [[ -z "$d" ]]; then
    local runtime udid
    runtime=$(xcrun simctl list runtimes -j | python3 -I -c "
import json, re, sys
available = []
for runtime in json.load(sys.stdin)['runtimes']:
    identifier = runtime['identifier']
    match = re.fullmatch(r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)-(\d+)(?:-(\d+))?', identifier)
    if match and runtime['isAvailable']:
        version = tuple(map(int, match.groups(default='0')))
        if version >= (26, 4, 0):
            available.append((version, identifier))
if not available:
    sys.exit('No available iOS 26.4+ simulator runtime.')
print(max(available)[1])
") || return $?

    udid=$(xcrun simctl create "iPhone 16 Pro" \
      com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro \
      "$runtime") || return $?
    d="platform=iOS Simulator,id=$udid"
  fi
  echo "$d"
}

guard_single() {
  local pids
  pids=$(pgrep -x xcodebuild || true)
  if [[ -n "$pids" ]]; then
    echo "xcodebuild is already running (pid $pids, running for $(ps -o etime= -p ${pids%%$'\n'*} | tr -d ' ')). Wait for it; builds run one at a time." >&2
    exit 75
  fi
}

run() { # run <logname> <xcodebuild args...>
  local name=$1; shift
  local log="$LOG_DIR/$name.log"
  guard_single
  echo "→ xcodebuild $* (log: $log)"
  local status=0
  xcodebuild "$@" >"$log" 2>&1 || status=$?
  grep -E "error:|warning: .*(deprecated|unused|never)|✘|Test run with|Executed .* tests|\*\* .* (SUCCEEDED|FAILED) \*\*" "$log" | tail -40 || true
  echo "exit $status"
  return $status
}

only=()
set_only() { # suites → -only-testing flags in $only (bash 3.2: no mapfile)
  local target=$1; shift
  only=("-only-testing:$target")
  [[ $# -eq 0 ]] && return
  only=(); local s; for s in "$@"; do only+=("-only-testing:$target/$s"); done
}

cmd=${1:-}; shift || true
case "$cmd" in
  build|test|retest|ui)
    DEST=$(dest)
    [[ $DEST == *id=?* ]] || { echo "No iOS 26.4+ simulator available and none could be created." >&2; exit 69; } ;;
esac
case "$cmd" in
  dest)    dest ;;
  build)   run build build-for-testing "${COMMON[@]}" -destination "$DEST" -configuration Debug ;;
  test)    set_only wristbandTests "$@"
           run test test "${COMMON[@]}" "${TEST_FLAGS[@]}" -destination "$DEST" "${only[@]}" ;;
  retest)  set_only wristbandTests "$@"
           run retest test-without-building "${COMMON[@]}" "${TEST_FLAGS[@]}" -destination "$DEST" "${only[@]}" ;;
  release) run release build "${COMMON[@]}" -destination "generic/platform=iOS" -configuration Release \
             CODE_SIGNING_ALLOWED=NO ;;
  ui)      run ui test "${COMMON[@]}" "${TEST_FLAGS[@]}" -destination "$DEST" \
             -only-testing:wristbandUITests/wristbandUITests/testExample ;;
  stop)    xcrun simctl shutdown all ;;
  *)       sed -n '2,11p' "$0"; exit 64 ;;
esac
