/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.core.*
import std.fs.*
import std.env

main(): Int64 {
    let exe_path = Path(env.getCommandLine()[0])
    let filename = exe_path.fileName

    // main is added to be able to run it just by `cjpm run`
    return if (filename == "cjenv" || filename == "cjsdk" || filename == "main") {
        cjsdk()
    } else {
        forward(filename, env.getCommandLine()[1..])[0]
    }
}
