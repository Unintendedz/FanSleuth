#!/bin/zsh
# SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

project_dir="${0:A:h:h}"
test_build_script="$(/usr/bin/mktemp "$project_dir/.build-app-metadata-test.XXXXXX")"
trap '/bin/rm -f "$test_build_script"' EXIT

wrapper="$project_dir/Tests/Fixtures/codesign-with-finder-metadata.sh"
/usr/bin/sed "s|/usr/bin/codesign|$wrapper|g" \
  "$project_dir/build-app.sh" > "$test_build_script"
/bin/chmod 755 "$test_build_script" "$wrapper"

"$test_build_script" >/dev/null
/usr/bin/codesign --verify --deep --strict --verbose=2 \
  "$project_dir/.dist/FanSleuth.app"
