#!/bin/bash
set -e
V=$1
[ -z "$V" ] && { echo "Use: bash release.sh 1.3.0"; exit 1; }
gh release view "v$V" >/dev/null 2>&1 && { echo "v$V already exists, use a new number"; exit 1; }
rm -rf apk
N=$(grep '^version:' pubspec.yaml | sed 's/.*+//')
sed -i "s/^version: .*/version: $V+$((N+1))/" pubspec.yaml
git add .
git commit -m "Release $V"
git push
SHA=$(git rev-parse HEAD)
RUN=""
echo "Waiting for the build to start..."
while [ -z "$RUN" ]; do
  sleep 5
  RUN=$(gh run list -w "Build APK" -c "$SHA" -L 1 --json databaseId -q ".[].databaseId")
done
gh run watch "$RUN" --exit-status
gh run download "$RUN" -n modern-notes-32bit -D apk
mv apk/*.apk "apk/modern-notes-v$V.apk"
gh release create "v$V" "apk/modern-notes-v$V.apk" --title "Modern Notes v$V" --notes "Version $V"
rm -rf apk
