#!/bin/zsh
# SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

project_dir="${0:A:h:h}"
"$project_dir/build-app.sh" >/dev/null
/usr/bin/swift "$project_dir/Tests/LocalizationChecks.swift" \
  "$project_dir/.dist/FanSleuth.app"
