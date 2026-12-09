#!/usr/bin/env bash
# deploy.sh: pull, build next to the live build, switch, check (Linux, systemd user unit).
#
#   ./deploy.sh             pull + test + build + switch
#   ./deploy.sh --no-pull   deploy what's checked out (run `npm ci` yourself if package-lock.json changed)
#   ./deploy.sh --rollback  put the previous build back
#
# The unit (default tjabo-dev, override with TJABO_UNIT) runs `npm start` in this folder (port 8000).
# The new build is made in .next-build while the site keeps serving .next, smoke-tested on a spare port
# (npm run check) and only then switched in: .next → .next-prev, .next-build → .next, one restart.
# It must answer /api/health with its own BUILD_ID and serve the home page within 60 s, or .next-prev comes back.
# A failed test, build or smoke test never touches the live site.
set -euo pipefail
cd "$(dirname "$0")"
unit=${TJABO_UNIT:-tjabo-dev}
base="http://127.0.0.1:8000"

say() { echo "[deploy] $*"; }
live_build() { curl -fsS -m 5 "$base/api/health" 2>/dev/null | sed -n 's/.*"build":"\([^"]*\)".*/\1/p'; }
came_up() { # came_up BUILD_ID: the unit serves that build, the home page and one of its scripts
	local html asset
	for _ in $(seq 60); do
		sleep 1
		[[ $(live_build) == "$1" ]] || continue
		html=$(curl -fsS -m 10 "$base/") || continue
		asset=$(grep -o '/_next/static/[^" \\]*\.js' <<<"$html" | head -1)
		[[ -z $asset ]] || curl -fsS -m 10 -o /dev/null "$base$asset" || continue
		curl -fsS -m 10 -o /dev/null "$base/sv" && return 0
	done
	return 1
}
rollback() {
	[[ -f .next-prev/BUILD_ID ]] || { say "no previous build to go back to"; return 1; }
	rm -rf .next-failed
	mv .next .next-failed
	mv .next-prev .next
	systemctl --user restart "$unit"
	came_up "$(cat .next/BUILD_ID)" && say "back on build $(cat .next/BUILD_ID) (the other one is in .next-failed)"
}

case ${1:-} in
	--rollback) rollback; exit ;;
	--no-pull | "") ;;
	*) echo "usage: deploy.sh [--no-pull | --rollback]" >&2; exit 2 ;;
esac

before=$(git rev-parse HEAD)
[[ ${1:-} == --no-pull ]] || git pull --ff-only
if [[ ! -d node_modules ]] || ! git diff --quiet "$before" HEAD -- package-lock.json; then
	say "npm ci"
	npm ci --no-audit --no-fund
fi
say "tests"
npm test >/dev/null || { say "tests failed: nothing changed"; exit 1; }
say "build"
rm -rf .next-build
NEXT_DIST_DIR=.next-build NEXT_TELEMETRY_DISABLED=1 nice -n 10 npm run build >/dev/null || { say "build failed: nothing changed"; exit 1; }
NEXT_DIST_DIR=.next-build npm run check || { say "smoke test failed: nothing changed"; exit 1; }
new=$(cat .next-build/BUILD_ID)

rm -rf .next-prev
[[ ! -d .next ]] || mv .next .next-prev
mv .next-build .next
systemctl --user restart "$unit"
if came_up "$new"; then
	say "live: build $new ($(git log --oneline -1))"
else
	say "build $new did not come up: rolling back"
	rollback
	exit 1
fi
