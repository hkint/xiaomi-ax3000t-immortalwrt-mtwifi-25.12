#!/usr/bin/env bash
set -euo pipefail

# Install the latest ARM64 musl sing-box binary for momo in an OpenWrt tree.
SRC="${1:?usage: install-sing-box.sh <openwrt-src> [official|refind]}"
SING_BOX_SOURCE="${2:-official}"
case "$SING_BOX_SOURCE" in
  official) RELEASE_REPO="SagerNet/sing-box" ;;
  refind) RELEASE_REPO="reF1nd/sing-box-releases" ;;
  *) echo "unsupported sing-box source: $SING_BOX_SOURCE (expected official or refind)" >&2; exit 1 ;;
esac
cd "$SRC"

mapfile -d '' -t momo_makefiles < <(find feeds/ -path '*/momo/*' -name Makefile -print0)
[ "${#momo_makefiles[@]}" -gt 0 ] || {
  echo "momo Makefile not found in feeds" >&2
  exit 1
}
for makefile in "${momo_makefiles[@]}"; do
  sed -i 's/+sing-box//g' "$makefile"
  if grep -q '+sing-box' "$makefile"; then
    echo "failed to remove momo's sing-box dependency: $makefile" >&2
    exit 1
  fi
done

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
mkdir -p files/usr/bin
gh release download -R "$RELEASE_REPO" \
  --pattern '*linux-arm64-musl.tar.gz' \
  --dir "$tmp_dir"
mapfile -t archives < <(find "$tmp_dir" -maxdepth 1 -type f -name '*linux-arm64-musl.tar.gz' -print)
[ "${#archives[@]}" -eq 1 ] || {
  echo "expected exactly one linux-arm64-musl archive from $RELEASE_REPO, found ${#archives[@]}" >&2
  exit 1
}
archive="${archives[0]}"
archive_name="${archive##*/}"
case "$archive_name" in
  sing-box-*-linux-arm64-musl.tar.gz) ;;
  *) echo "unexpected sing-box archive name: $archive_name" >&2; exit 1 ;;
esac
sing_box_version="${archive_name#sing-box-}"
sing_box_version="${sing_box_version%-linux-arm64-musl.tar.gz}"
[ -n "$sing_box_version" ] || { echo "failed to determine sing-box version from $archive_name" >&2; exit 1; }
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "version=$sing_box_version"
    echo "release_repo=$RELEASE_REPO"
  } >> "$GITHUB_OUTPUT"
fi
tar -tzf "$archive" > "$tmp_dir/archive-members"
mapfile -t sing_box_members < <(grep -E '(^|/)sing-box$' "$tmp_dir/archive-members" || true)
[ "${#sing_box_members[@]}" -eq 1 ] || {
  echo "expected exactly one sing-box binary in archive, found ${#sing_box_members[@]}" >&2
  exit 1
}
tar -xOzf "$archive" -- "${sing_box_members[0]}" > files/usr/bin/sing-box
chmod +x files/usr/bin/sing-box
file files/usr/bin/sing-box | grep -q 'ARM aarch64'
