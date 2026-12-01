#!/bin/bash
# Assemble a published official-core runtime plus the platform adapters.
# Usage: assemble-macos.sh <staging-dir> <code-signing-identity>
set -eu
work=$1
identity=$2
repo=$(cd "$(dirname "$0")/.." && pwd)
version=$(/usr/bin/xmllint --xpath "string(/Project/PropertyGroup/SefirahVersion)" "$repo/src/Directory.Build.props")
build=$(/usr/bin/xmllint --xpath "string(/Project/PropertyGroup/SefirahMacBuild)" "$repo/src/Directory.Build.props")
case "$work" in /tmp/.agents/*) ;; *) echo 'Staging must be under /tmp/.agents' >&2; exit 1;; esac
app="$work/Sefirah.app"
test ! -e "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Library/LaunchServices"
extension="$app/Contents/PlugIns/SefirahShare.appex"
mkdir -p "$extension/Contents/MacOS" "$extension/Contents/Resources"
cp "$repo/packaging/macos/sefirah-share-info.plist" "$extension/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$extension/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build" "$extension/Contents/Info.plist"
clang -O2 -Wall -Wextra -Werror -fobjc-arc -arch arm64 -mmacosx-version-min=11.0 \
    -fapplication-extension -e _NSExtensionMain -framework AppKit -framework UniformTypeIdentifiers "$repo/tools/mac-share-extension.m" \
    -o "$extension/Contents/MacOS/SefirahShare"
cp "$work/AppIcon.icns" "$extension/Contents/Resources/AppIcon.icns"
tar -xzf "$work/mac-runtime.tar.gz" -C "$app/Contents/Resources"
runtime="$app/Contents/Resources/runtime"
clang -O2 -Wall -Wextra -Werror -arch arm64 "$repo/tools/mac-launcher.c" -o "$app/Contents/MacOS/Sefirah.Desktop"
clang -O2 -Wall -Wextra -Werror -arch arm64 -dynamiclib -framework AppKit -framework ServiceManagement "$repo/tools/mac-app-lifecycle.m" -o "$runtime/libSefirahMacLifecycle.dylib"
clang -O2 -Wall -Wextra -Werror -arch arm64 -dynamiclib -framework Foundation -framework CoreAudio "$repo/tools/mac-audio.m" -o "$runtime/libSefirahMacAudio.dylib"
clang -O2 -Wall -Wextra -Werror -fobjc-arc -arch arm64 -dynamiclib -framework AppKit -framework UserNotifications "$repo/tools/mac-notifications.m" -o "$runtime/libSefirahMacNotifications.dylib"
clang -O2 -Wall -Wextra -Werror -fobjc-arc -arch arm64 -dynamiclib -framework AppKit \
    "$repo/tools/mac-share-ui.m" -o "$runtime/libSefirahMacShare.dylib"
clang -O2 -Wall -Wextra -Werror -arch arm64 -framework AppKit "$repo/tools/mac-login-launcher.m" -Wl,-sectcreate,__TEXT,__info_plist,"$repo/packaging/macos/SefirahLoginLauncher-Info.plist" -o "$app/Contents/Library/LaunchServices/SefirahLoginLauncher"
cp "$work/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
# Official scrcpy release from fetch-scrcpy-macos.sh; scrcpy finds scrcpy-server and icons beside itself.
test -x "$work/scrcpy/scrcpy"
cp -R "$work/scrcpy" "$app/Contents/Resources/scrcpy"
chmod +x "$app/Contents/Resources/scrcpy/scrcpy" "$app/Contents/Resources/scrcpy/adb"
# App-local SFTP/WebDAV bridge, mounted by the built-in macOS WebDAV filesystem.
test -x "$work/rclone/rclone"
cp -R "$work/rclone" "$app/Contents/Resources/rclone"
clang -O2 -Wall -Wextra -Werror -arch arm64 "$repo/tools/mac-storage-worker.c" -o "$app/Contents/Resources/rclone/SefirahStorageWorker"
GOCACHE="$work/go-cache" GOOS=darwin GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -o "$app/Contents/Resources/rclone/SefirahStorageProxy" "$repo/tools/mac-storage-proxy.go"
go_root=$(go env GOROOT)
go_license="$go_root/LICENSE"
if test ! -f "$go_license"; then go_license="$go_root/../LICENSE"; fi
cp "$go_license" "$app/Contents/Resources/rclone/SefirahStorageProxy-Go-LICENSE.txt"
chmod +x "$app/Contents/Resources/rclone/rclone"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Sefirah.Desktop</string>
<key>CFBundleIdentifier</key><string>com.castle.sefirah</string>
<key>CFBundleName</key><string>Sefirah</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$build</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>LSMinimumSystemVersion</key><string>11.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>Sefirah switches this Mac's Bluetooth on or off when a paired device you allowed asks for it.</string>
<key>NSLocalNetworkUsageDescription</key><string>Sefirah finds and connects to your paired phones and computers on the local network.</string>
<key>NSBonjourServices</key><array><string>_sefirah._udp</string></array>
</dict></plist>
PLIST
chmod +x "$runtime/Sefirah.Desktop"
while IFS= read -r -d '' binary; do
    if file -b "$binary" | grep -q 'Mach-O'; then codesign --force --sign "$identity" "$binary"; fi
done < <(find "$runtime" "$app/Contents/Resources/scrcpy" "$app/Contents/Resources/rclone" -type f -print0)
codesign --force --sign "$identity" "$app/Contents/MacOS/Sefirah.Desktop"
codesign --force --sign "$identity" "$app/Contents/Library/LaunchServices/SefirahLoginLauncher"
codesign --force --identifier com.castle.sefirah.share --sign "$identity" \
    --entitlements "$repo/packaging/macos/sefirah-share.entitlements" "$extension"
codesign --force --identifier com.castle.sefirah --sign "$identity" \
    --entitlements "$repo/packaging/macos/sefirah-app.entitlements" "$app"
codesign --verify --deep --strict "$app"
for signed in "$app" "$extension"; do
    requirement=$(codesign -d -r- "$signed" 2>&1)
    echo "$requirement"
    [[ "$requirement" == *"certificate leaf"* ]] || { echo "Missing certificate identity: $signed" >&2; exit 1; }
done
echo "Assembled and verified $app"
