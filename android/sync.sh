#!/usr/bin/env bash
# Sync in chunks and delete git objects after each one, to fit on a small runner.
set -euo pipefail
prune="$(cd "$(dirname "$0")" && pwd)/prune.sh"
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
sync_list() {
  local d c p attempt ok
  d=$(mktemp -d)
  split -l "$2" "$1" "$d/c_"
  for c in "$d"/c_*; do
    mapfile -t p < "$c"
    ok=
    for attempt in 1 2 3; do
      if repo sync -c -j4 --force-sync --no-clone-bundle --no-tags --optimized-fetch "${p[@]}"; then ok=1; break; fi
      sleep 30
    done
    [ -n "$ok" ] || { echo "::error::sync failed"; exit 1; }
    find .repo/projects .repo/project-objects \( -path '*/objects/pack/*' -o -path '*/lfs/objects/*' \) -type f -delete
    free_gb=$(df --output=avail -BG . | tail -1 | tr -dc 0-9)
    echo "free: ${free_gb}G"
    if [ "$free_gb" -lt 12 ]; then
      du -h --max-depth=3 . 2>/dev/null | sort -hr | head -30
      echo "::error::disk nearly full during sync (${free_gb}G left)"
      exit 1
    fi
  done
}

# Toolchains first, then prune them before the rest arrives.
grep -E '^(prebuilts/|vendor/lineage$|build/soong$)' /tmp/projects > /tmp/first
grep -vxF -f /tmp/first /tmp/projects > /tmp/rest
sync_list /tmp/first 10
bash "$prune" .
sync_list /tmp/rest 60

# The download cache is not needed to build; keep a manifest copy for tools that ask for one.
repo manifest -o .build-manifest.xml
rm -rf .repo
mkdir -p .repo/repo
printf '#!/bin/sh\ncat "%s/.build-manifest.xml"\n' "$PWD" > .repo/repo/repo
chmod +x .repo/repo/repo
bash "$prune" .
