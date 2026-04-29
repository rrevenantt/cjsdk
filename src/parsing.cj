/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.core.*
import std.regex.*

public func parseVersionArg(args: Array<String>): (String, Array<String>) {
    parseVersionArgWithDefault(args, None)
}

public func parseVersionArgWithDefault(args: Array<String>, envDefault: Option<String>): (String, Array<String>) {
    if (let Some(true) <- args.get(0)?.startsWith("+")) {
        (args[0][1..], args[1..])
    } else if (let Some(v) <- envDefault) {
        if (!v.isEmpty()) {
            (v, args)
        } else {
            ("default", args)
        }
    } else {
        ("default", args)
    }
}

public func parseNightlyDate(name: String): Option<String> {
    let nightlyRegex = Regex("nightly-([0-9]{4})-([0-9]{2})-([0-9]{2})")
    if (let Some(caps) <- nightlyRegex.find(name, group: true)) {
        Some("${caps.matchString(1)}${caps.matchString(2)}${caps.matchString(3)}")
    } else {
        None
    }
}

public func extractVersionName(name: String): String {
    let prefixLen = name.indexOf("|") ?? name.size
    name[0..prefixLen]
}

public func matchSdkAssetName(assetName: String, os: String, arch: String, datePattern: String): Bool {
    let regexSdk = Regex("cangjie-sdk-${os}-${arch}-1.*?${datePattern}[0-9]+(\\.1)?\\.tar\\.gz$")
    regexSdk.matches(assetName)
}

public func matchStdxAssetName(assetName: String, os: String, arch: String, datePattern: String): Bool {
    let regexStdx = Regex("cangjie-stdx-${os}-${arch}-1.*?${datePattern}[0-9]+(\\.1)?\\.zip$")
    regexStdx.matches(assetName)
}

public func generateNightlyNameFromUrl(url: String): Option<String> {
    let dateRegex = Regex("\\.20([0-9]{2})([0-9]{2})([0-9]{2})")
    if (let Some(caps) <- dateRegex.find(url, group: true)) {
        Some("nightly-20${caps.matchString(1)}-${caps.matchString(2)}-${caps.matchString(3)}")
    } else {
        None
    }
}

public func reorderRunArgs(args: Array<String>): Array<String> {
    if (args.size >= 2 && args[0].startsWith("+")) {
        var result = Array<String>(args.size, repeat: "")
        result[0] = args[1]
        result[1] = args[0]
        for (i in 2..args.size) {
            result[i] = args[i]
        }
        result
    } else {
        args
    }
}

public func isValidNightlyName(name: String): Bool {
    parseNightlyDate(name).isSome()
}
