#!/bin/sh
# A release build stops when the picture model is missing or is only a Git
# LFS pointer (a checkout without git-lfs): the app would build, but the
# photo search would quietly lose its picture match.
[ "$CONFIGURATION" = "Release" ] || exit 0
weights="$SRCROOT/Runner/PhotoModel/siglip2-base-patch16-224.mlmodelc/weights/weight.bin"
if [ ! -f "$weights" ] || [ "$(stat -f%z "$weights")" -lt 1000000 ]; then
  echo "error: the picture model is missing from ios/Runner/PhotoModel. Run 'git lfs pull' and build again."
  exit 1
fi
