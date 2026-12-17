#!/usr/bin/env bash
# Waits until the registry has the app's image for a tag (CI builds one per tag).
# Usage: wait-image.sh <tag> [--check] [--timeout=<seconds>]   (--check: look once, don't wait)
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

tag="" check=false timeout=1200
for a in "$@"; do
  case $a in
    --check) check=true ;;
    --timeout=*) timeout=${a#*=} ;;
    *) tag=$a ;;
  esac
done
require_project
is_version "$tag" || die "Usage: wait-image.sh <X.Y.Z> [--check] [--timeout=<seconds>]"

image="$(app_image prod):$tag"
if image_exists "$tag"; then ok "$image is in the registry"; exit 0; fi
$check && die "$image isn't in the registry"

say "Waiting for CI to build $image (up to $((timeout / 60)) min)"
start=$(date +%s)
while ! image_exists "$tag"; do
  [ $(($(date +%s) - start)) -ge "$timeout" ] && die "$image still isn't in the registry; check CI"
  sleep 20
done
ok "$image is in the registry ($(($(date +%s) - start))s)"
