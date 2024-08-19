package cjsdk

import std.argopt.*
import std.core.*
import std.time.*
import std.sync.*
import std.os.posix.*
import std.os.process.*
import std.io.*

import std.fs.*
import std.os.*
import std.collection.*

main(): Int64 {

    // workaround for current getArgs() limitation
    let cmdline = File.openRead("/proc/self/cmdline").readToEnd()
    var end = cmdline.size
    for (i in 0..cmdline.size) {
        if (cmdline[i] == 0){
            end = i
            break
        }
    }
    for (i in 0..cmdline.size) {
        if (cmdline[i] == 0){
            cmdline[i] = 0x20
        }
    }
    let exe_path = Path(String.fromUtf8(cmdline.slice(0,end)))
    let filename = exe_path.fileName.getOrThrow()

    // main is added to be able to run it just by `cjpm run`
    return if (filename == "cjenv" || filename == "cjsdk" || filename == "main") {
        cjsdk(String.fromUtf8(cmdline))
    } else {
        forward(filename, getArgs())[0]
    }

}

