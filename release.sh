#!/usr/bin/env bash
# Prepares release artifacts and their .sha256 files in ./release/<version>/.
# Does NOT commit, tag, push or create the GitHub Release.
#
# Usage: ./release.sh <version> [--native] [--container]
#   --native     also build the native executable for this platform
#   --container  build the native executable in a container (implies --native)
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:-}"
[[ -n "$VERSION" ]] || { echo "Usage: $0 <version> [--native] [--container]" >&2; exit 1; }
shift
NATIVE=false; CONTAINER=false
for a in "$@"; do
  case "$a" in
    --native) NATIVE=true ;;
    --container) NATIVE=true; CONTAINER=true ;;
    *) echo "Unknown option: $a" >&2; exit 1 ;;
  esac
done

OUT="release/$VERSION"
rm -rf "$OUT"; mkdir -p "$OUT"

echo ">> Setting version $VERSION"
mvn -B -ntp -q versions:set -DnewVersion="$VERSION" -DgenerateBackupPoms=false
sed -i -E "s#(releases/download/)[^/]+/jasolo-[^\"]+-runner\.jar#\1$VERSION/jasolo-$VERSION-runner.jar#" jbang-catalog.json

echo ">> Building uber-jar"
mvn -B -ntp clean verify -Dprod
cp "target/jasolo-$VERSION-runner.jar" "$OUT/"

if $NATIVE; then
  echo ">> Building native executable"
  ARGS=(-Dprod -Dnative)
  $CONTAINER && ARGS+=(-Dquarkus.native.container-build=true)
  mvn -B -ntp clean verify "${ARGS[@]}"
  os=$($CONTAINER && echo linux || uname -s | tr '[:upper:]' '[:lower:]')
  arch=$(uname -m)
  cp "target/jasolo-$VERSION-runner" "$OUT/jasolo-$VERSION-$os-$arch"
fi

echo ">> Generating checksums"
(cd "$OUT" && for f in $(ls | grep -v '\.sha256$'); do sha256sum "$f" > "$f.sha256"; done)

echo
echo "Release assets in $OUT:"
ls -l "$OUT"
cat <<EOF

Next: review 'git diff', commit, tag $VERSION, push with tags, then create the
GitHub Release and attach everything in $OUT.
Afterwards bump to the next dev version: mvn versions:set -DnewVersion=<next>-SNAPSHOT
EOF
