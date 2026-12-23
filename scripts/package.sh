#!/bin/sh
# Build release and assemble an ad-hoc signed dist/Vyt.app.
#   --open       launch it afterwards
#   --universal  one app for Apple silicon and Intel (what releases ship)
# VERSION=1.2.3 sets the version the app reports (the release workflow passes the tag's).
set -eu
cd "$(dirname "$0")/.."

open_after=false
arch_flags=
for arg in "$@"; do
  case $arg in
    --open) open_after=true ;;
    --universal) arch_flags="--arch arm64 --arch x86_64" ;;
    *) echo "package.sh: unknown option $arg" >&2; exit 2 ;;
  esac
done
version=${VERSION:-0.1.0}
build_number=${BUILD_NUMBER:-1}

# shellcheck disable=SC2086  # arch_flags is two words on purpose
swift build -c release $arch_flags
app=dist/Vyt.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# shellcheck disable=SC2086
cp "$(swift build -c release $arch_flags --show-bin-path)/Vyt" "$app/Contents/MacOS/Vyt"

# App icon: every size iconutil wants, scaled from Resources/AppIcon.png.
iconset=$(mktemp -d)/AppIcon.iconset
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size Resources/AppIcon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Resources/AppIcon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
# What the app updates itself with.
cp install.sh "$app/Contents/Resources/install.sh"
cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Vyt</string>
  <key>CFBundleIdentifier</key><string>local.vyt</string>
  <key>CFBundleName</key><string>Vyt</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build_number</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - "$app"
echo "Built $app"
if $open_after; then open "$app"; fi
