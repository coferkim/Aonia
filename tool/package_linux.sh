#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."

version=$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)\+[0-9]+$/\1/p' pubspec.yaml)
[[ -n "$version" ]] || { echo 'Missing release version in pubspec.yaml' >&2; exit 1; }
arch=$(dpkg --print-architecture)
case "$arch" in
  amd64) flutter_arch=x64; machine='Advanced Micro Devices X86-64' ;;
  arm64) flutter_arch=arm64; machine=AArch64 ;;
  *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac

bundle="build/linux/$flutter_arch/release/bundle"
out="build/releases/$version"
test -x "$bundle/aonia"
test -f "$bundle/lib/libapp.so"
test -f "$bundle/lib/libflutter_linux_gtk.so"
test -f "$bundle/data/flutter_assets/AssetManifest.bin"
LC_ALL=C readelf -h "$bundle/aonia" | grep -F "$machine"
mkdir -p "$out"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
root="$stage/deb"
app="$root/opt/aonia"
install -d "$app" "$root/DEBIAN" "$root/usr/bin" "$root/usr/share/applications"
cp -a "$bundle/." "$app/"
install -m 644 LICENSE THIRD_PARTY_NOTICES.md "$app/"

# Archive the complete Flutter bundle, not just its launcher.
tar -czf "$out/Aonia-Linux-$arch.tar.gz" -C "$root/opt" aonia

ln -s /opt/aonia/aonia "$root/usr/bin/aonia"
install -Dm644 assets/brand/aonia.png "$root/usr/share/icons/hicolor/256x256/apps/com.aonia.aonia.png"
printf '%s\n' \
  '[Desktop Entry]' 'Type=Application' 'Name=Aonia' 'Exec=aonia' \
  'Icon=com.aonia.aonia' 'Categories=AudioVideo;Audio;Player;' 'Terminal=false' \
  > "$root/usr/share/applications/com.aonia.aonia.desktop"
printf '%s\n' \
  'Package: aonia' "Version: $version" "Architecture: $arch" \
  'Section: sound' 'Priority: optional' 'Maintainer: Aonia <coferkim@users.noreply.github.com>' \
  'Depends: libc6 (>= 2.35), libstdc++6, libgtk-3-0, libgstreamer1.0-0, libgstreamer-plugins-base1.0-0, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-libav' \
  'Homepage: https://github.com/coferkim/Aonia' \
  'Description: Unofficial NetEase Cloud Music client' \
  > "$root/DEBIAN/control"
dpkg-deb --root-owner-group --build "$root" "$out/Aonia-Linux-$arch.deb"
