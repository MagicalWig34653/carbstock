#!/bin/bash
# App and UI tests on a simulator of their own: created here, deleted at the end. Used by CI, the local recipe and by hand.
# Usage: scripts/app-tests.sh [-only-testing:CarbStockUITests/Class/test …]     (no argument: everything)
# CARBSTOCK_LOOK: light (default), dark or both (every review picture in both looks). CARBSTOCK_SHOTS: folder for the pictures. CARBSTOCK_DERIVED: build folder.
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
state="/private/var/tmp/com.apple.CoreSimulator.SimDevice.$device" # belongs to the launchd of this simulator
trap 'xcrun simctl shutdown "$device" >/dev/null 2>&1 || true; xcrun simctl delete "$device" >/dev/null 2>&1 || true; rm -rf "$state"' EXIT

# Services of the simulated iPhone that neither the app nor a test uses (Siri, wallpaper, search, widgets, push, news, home, music, …). A CI Mac
# has 7 GB and three cores: with all of them running it had no free memory, and `apsd` with its log took two of the cores.
# Not on the list: files, notifications, keyboard, health, contacts, installing and starting apps. `sleepd` has to stay, the
# alarm service asks for it without end, and `gamed` and `gamesaved`: without them ending an app takes ten seconds longer.
# Without the services of the watch (`nano…`) a boot never ends.
unused=(accessibility.axassetsd accessibility.heard activityawardsd activitysharingd amsaccountsd amsengagementd amsondevicestoraged
  announced ap.adprivacyd ap.promotedcontentd appleaccountd appstorecomponentsd appstored apsd assetsubscriptiond
  assistant_cdmd assistant_service assistantd avatarsd avconferenced biomesyncd bookdatastored businessservicesd calaccessd
  callintelligenced carkitd cdpd chronod ClipServices.clipserviced cloudphotod cmfsyncagent commandandcontrol corespeechd
  dataaccess.dataaccessd diagnosticextensionsd dmd donotdisturbd eligibilityd email.maild exchangesyncd familycircled
  FamilyControlsAgent familynotification fileindexerd financed findmy.findmylocated finhealthd fitcore fitcore.session
  fitnesscoachingd fitnessintelligenced followupd generativeexperiencesd geoanalyticsd geod healthappd healthcontentd
  healtheventsd healthrecordsd homed homeeventsd hybridsearchd icloudmailagent identityservicesd ids_simd imageplaygroundd
  imcore.imtransferagent ind intelligencecontextd intelligenceflowd intelligenceplatformd intelligencetasksd itunescloudd
  itunesstored knowledgeconstructiond linkd liveactivitiesd MapKit.SnapshotService maps.destinationd Maps.geocorrectiond
  Maps.mapspushd Maps.mapssyncd mediaanalysisd mediaanalysisd.service mediastream.mstreamd merchantd mlhostd mobileassetd
  modelcatalogd modelmanagerd musicd nanobackupd navd newsd parsec-fbf parsecd passd peopled photoanalysisd photosface
  PosterBoard proactiveeventtrackerd purplebuddy.budd rapportd remindd replicatord routined SafariBookmarksSyncAgent
  safetycheckd ScreenTimeAgent ScreenTimeSettingsAgent searchd sensorkitd sharingd shazamd shazameventsd
  siri.context.service siriactionsd siriinferenced siriknowledged sirittsd sociallayerd speechmaintenanced
  spotlightknowledged spotlightknowledged.updater StatusKitAgent stickersd suggestd synapse.contentlinkingd
  telephonyutilities.callservicesd textunderstandingd tipsd translationd triald tvremoted UsageTrackingAgent ValidUpdater
  videosubscriptionsd voicebankingd wcd weatherd WebBookmarks.webbookmarksd)
# Written before the first boot, so they never start. Taking them out of a booting simulator (`launchctl bootout`) waited up
# to four minutes on a CI Mac, and by then all of them were running. `simctl boot --disabledJob` has no effect with Xcode 27.3.
mkdir -m 700 "$state"
python3 -I -c 'import plistlib, sys
plistlib.dump({f"com.apple.{name}": True for name in sys.argv[2:]}, open(sys.argv[1], "wb"))' "$state/disabled.plist" "${unused[@]}"

settings=(-project CarbStock.xcodeproj -scheme CarbStock -derivedDataPath "$DERIVED"
  CODE_SIGNING_ALLOWED=NO CARBSTOCK_CLOUDKIT=NO COMPILATION_CACHE_ENABLE_CACHING=YES COMPILER_INDEX_STORE_ENABLE=NO)
xcodebuild build-for-testing "${settings[@]}" -destination 'generic/platform=iOS Simulator' "ARCHS=$(uname -m)" \
  -showBuildTimingSummary >"$BUILD_LOG" 2>&1 || { grep -E "error:|\*\* " "$BUILD_LOG" | sort -u; exit 1; }
since build
# Not beside the build: a CI Mac has no memory for both, each waited for the other and together they took ten minutes.
booting=$SECONDS
xcrun simctl boot "$device"
perl -e 'alarm 900; exec @ARGV' xcrun simctl bootstatus "$device" >/dev/null ||
  { echo "error: the simulator does not boot; with a new iOS, check the list of unused services"; exit 1; }
off="$(xcrun simctl spawn "$device" launchctl print-disabled user/foreground | grep -c '=> disabled')" || true
[ "$off" = "${#unused[@]}" ] || echo "warning: $off of ${#unused[@]} unused services are off, the run will be slow"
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
