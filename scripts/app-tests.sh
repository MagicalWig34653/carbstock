#!/bin/bash
# App and UI tests on a simulator of their own: created here, deleted at the end. Used by CI, the local recipe and by hand.
# Usage: scripts/app-tests.sh [-only-testing:CarbStockUITests/Class/test …]     (no argument: everything)
# CARBSTOCK_LOOK: light (default), dark or both (every review picture in both looks). CARBSTOCK_SHOTS: folder for the pictures. CARBSTOCK_DERIVED: build folder.
# CARBSTOCK_SIMULATOR: archive of a simulator that has booted before; the first boot of a new one takes minutes on a CI Mac.
# Without the archive the run boots a new one, and with CARBSTOCK_SAVE_SIMULATOR=true it also writes the archive.
set -euo pipefail
cd "$(dirname "$0")/.."
DERIVED="${CARBSTOCK_DERIVED:-build/DerivedData}"
LOOK="${CARBSTOCK_LOOK:-light}"
SHOTS="${CARBSTOCK_SHOTS:-$PWD/build/shots}"
LOG="$DERIVED/app-tests.log"
BUILD_LOG="$DERIVED/build.log"
mkdir -p "$SHOTS" "$DERIVED"
since() { echo "== $1: $((SECONDS - ${2:-0})) s"; }

xcodegen generate --quiet
read -r runtime root < <(xcrun simctl list runtimes ios -j | python3 -I -c 'import json,sys,re
r = [r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and re.search(r"iOS-\d+-\d+$", r["identifier"])][-1]
print(r["identifier"], r["runtimeRoot"])')
device="$(xcrun simctl create "CarbStock tests $$" 'iPhone 18 Pro' "$runtime")"
trap 'xcrun simctl shutdown "$device" >/dev/null 2>&1 || true; xcrun simctl delete "$device" >/dev/null 2>&1 || true' EXIT

home="$HOME/Library/Developer/CoreSimulator/Devices/$device"
archive="${CARBSTOCK_SIMULATOR:-}"
if [ -s "$archive" ]; then
  rm -rf "$home/data"
  tar -C "$home" -xzf "$archive"
fi

# Services of the simulated iPhone that neither the app nor a test uses (Siri, widgets, push, news, home, music, …). A CI Mac
# has 7 GB and three cores: with all of them running it had no free memory, and `apsd` with its log took two of the cores.
# Not on the list: files, notifications, keyboard, health, contacts, installing and starting apps. `sleepd` has to stay, the
# alarm service asks for it without end, and `gamed` and `gamesaved`: without them ending an app takes ten seconds longer.
# Without the services of the watch (`nano…`) a boot never ends.
unused=(accessibility.heard activityawardsd activitysharingd amsaccountsd amsengagementd amsondevicestoraged announced
  ap.adprivacyd ap.promotedcontentd appstorecomponentsd appstored apsd assistant_cdmd assistant_service assistantd avatarsd
  avconferenced biomesyncd bookdatastored businessservicesd calaccessd callintelligenced chronod cloudphotod
  commandandcontrol corespeechd dataaccess.dataaccessd email.maild exchangesyncd familycircled familynotificationd financed
  findmy.findmylocated finhealthd fitcore fitcore.session fitnesscoachingd fitnessintelligenced generativeexperiencesd
  geoanalyticsd healthappd healthcontentd healtheventsd healthrecordsd homed homeeventsd icloudmailagent imageplaygroundd
  imtransferagent intelligencecontextd intelligenceflowd intelligenceplatformd intelligencetasksd itunescloudd itunesstored
  knowledgeconstructiond Maps.geocorrectiond Maps.mapssyncd Maps.pushdaemon maps.destinationd mediaanalysisd
  mediaanalysisd.service mediastream.mstreamd merchantd mlhostd modelcatalogd modelmanagerd musicd nanobackupd navd newsd
  parsec-fbf parsecd passd peopled photoanalysisd photosface proactiveeventtrackerd rapportd remindd routined safetycheckd
  ScreenTimeAgent ScreenTimeSettingsAgent sensorkitd shazamd shazameventsd siriactionsd siriinferenced siriknowledged
  sirittsd sociallayerd speechmaintenanced spotlightknowledged spotlightknowledged.updater StatusKitAgent stickersd suggestd
  synapse.contentlinkingd textunderstandingd tipsd translationd triald tvremoted UsageTrackingAgent ValidUpdater
  videosubscriptionsd voicebankingd wcd weatherd)

settings=(-project CarbStock.xcodeproj -scheme CarbStock -derivedDataPath "$DERIVED"
  CODE_SIGNING_ALLOWED=NO CARBSTOCK_CLOUDKIT=NO COMPILATION_CACHE_ENABLE_CACHING=YES COMPILER_INDEX_STORE_ENABLE=NO)
xcodebuild build-for-testing "${settings[@]}" -destination 'generic/platform=iOS Simulator' "ARCHS=$(uname -m)" \
  -showBuildTimingSummary >"$BUILD_LOG" 2>&1 || { grep -E "error:|\*\* " "$BUILD_LOG" | sort -u; exit 1; }
since build
jobs=("${unused[@]/#/$root/System/Library/LaunchDaemons/com.apple.}")
boot() {
  xcrun simctl boot "$device" # its option --disabledJob has no effect with Xcode 27.3, so they are taken out before they get going
  xcrun simctl spawn "$device" launchctl bootout user/foreground "${jobs[@]/%/.plist}" || true
  perl -e 'alarm 900; exec @ARGV' xcrun simctl bootstatus "$device" >/dev/null ||
    { echo "error: the simulator does not boot; with a new iOS, check the list of unused services"; exit 1; }
}
# Not beside the build: a CI Mac has no memory for both, each waited for the other and together they took ten minutes.
booting=$SECONDS
boot
if [ -n "$archive" ] && [ ! -s "$archive" ] && [ "${CARBSTOCK_SAVE_SIMULATOR:-}" = true ]; then
  xcrun simctl shutdown "$device"
  mkdir -p "$(dirname "$archive")"
  tar -C "$home" -czf "$archive" data
  boot
fi
since boot "$booting"
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100

started=$SECONDS
set +e # the exit status of xcodebuild counts, not the one of the filter behind it
TEST_RUNNER_CARBSTOCK_SHOTS="$SHOTS" TEST_RUNNER_CARBSTOCK_LOOK="$LOOK" \
  xcodebuild test-without-building "${settings[@]}" -destination "id=$device" -parallel-testing-enabled NO \
  -collect-test-diagnostics never "$@" 2>&1 | tee "$LOG" |
  grep --line-buffered -E "^Test Case .*(passed|failed|skipped)|error:|✘|Test run with|Executed [0-9]+ test|\*\* TEST"
status=${PIPESTATUS[0]}
set -e
since tests "$started"
# A test that silently did not run is as bad as a failed one.
python3 -I scripts/test_level.py ran "$LOG" "$@" || status=1
python3 -I scripts/pruefe-app-icon.py "$DERIVED/Build/Products/Debug-iphonesimulator/CarbStock.app" || status=1
since total
exit "$status"
