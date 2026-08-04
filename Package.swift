// swift-tools-version: 5.9
// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "FanSleuth",
    platforms: [.macOS("15.0")],
    products: [
        .library(name: "FanSleuthCore", targets: ["FanSleuthCore"]),
        .executable(name: "FanSleuth", targets: ["FanSleuth"]),
        .executable(name: "FanSleuthCoreChecks", targets: ["FanSleuthCoreChecks"]),
    ],
    targets: [
        .target(name: "FanSleuthCore"),
        .executableTarget(
            name: "FanSleuth",
            dependencies: ["FanSleuthCore"],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .executableTarget(
            name: "FanSleuthCoreChecks",
            dependencies: ["FanSleuthCore"],
            path: "Tests/FanSleuthCoreChecks"
        ),
    ]
)
