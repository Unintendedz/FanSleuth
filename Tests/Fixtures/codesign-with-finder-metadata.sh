#!/bin/zsh
# SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

/usr/bin/codesign "$@"
app_dir="${argv[-1]}"
/usr/bin/xattr -d com.apple.FinderInfo "$app_dir" 2>/dev/null || true
/usr/bin/xattr -wx com.apple.FinderInfo \
  "0000000000000000000000000000000000000000000000000000000000000000" \
  "$app_dir"
