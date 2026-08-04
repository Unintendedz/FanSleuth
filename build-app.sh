#!/bin/zsh
# SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

project_dir="${0:A:h}"
app_dir="$project_dir/.dist/风扇侦探.app"

cd "$project_dir"
swift build -c release --product FanSleuth

/bin/mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
/usr/bin/ditto "$project_dir/.build/release/FanSleuth" "$app_dir/Contents/MacOS/FanSleuth"
/usr/bin/ditto "$project_dir/Packaging/Info.plist" "$app_dir/Contents/Info.plist"
/usr/bin/ditto "$project_dir/LICENSE" "$app_dir/Contents/Resources/License.txt"
/usr/bin/ditto "$project_dir/Packaging/ThirdPartyNotices.txt" "$app_dir/Contents/Resources/ThirdPartyNotices.txt"
/bin/chmod 755 "$app_dir/Contents/MacOS/FanSleuth"
/usr/bin/xattr -cr "$app_dir"
/usr/bin/codesign --force --deep --sign - --identifier com.local.fansleuth "$app_dir"
/usr/bin/xattr -d com.apple.FinderInfo "$app_dir" 2>/dev/null || true

echo "$app_dir"
