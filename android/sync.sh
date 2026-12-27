#!/usr/bin/env bash
# Sync in chunks and delete git objects after each one, to fit on a small runner.
set -euo pipefail
cd "$1"
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --depth=1 --git-lfs
mkdir -p .repo/local_manifests
cp "$2" .repo/local_manifests/alioth.xml
repo manifest -o /tmp/manifest.xml
python3 - <<'PY'
import xml.etree.ElementTree as ET
paths = set()
for p in ET.parse('/tmp/manifest.xml').getroot().findall('project'):
    groups = set(p.get('groups', '').replace(' ', '').split(',')) - {''}
    if 'notdefault' in groups or ('darwin' in groups and 'linux' not in groups):
        continue
    paths.add(p.get('path', p.get('name')))
open('/tmp/projects', 'w').write('\n'.join(sorted(paths)) + '\n')
PY
split -l 100 /tmp/projects /tmp/chunk_
for c in /tmp/chunk_*; do
  mapfile -t projs < "$c"
  ok=
  for attempt in 1 2 3; do
    if repo sync -c -j4 --force-sync --no-clone-bundle --no-tags --optimized-fetch "${projs[@]}"; then ok=1; break; fi
    sleep 30
  done
  [ -n "$ok" ] || { echo "::error::sync failed"; exit 1; }
  find .repo/projects .repo/project-objects \( -path '*/objects/pack/*' -o -path '*/lfs/objects/*' \) -type f -delete
  df -h . | tail -1
done
rm -rf prebuilts/clang/host/darwin-x86 prebuilts/rust/darwin-x86 prebuilts/gcc/darwin-x86
