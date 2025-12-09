package cjsdk

import std.core.*
import std.io.*
import std.fs.*
import std.env



main(): Int64 {

    // workaround for current getArgs() limitation
    // let cmdline = readToEnd(File("/proc/self/cmdline", Read))
    // var end = cmdline.size
    // for (i in 0..cmdline.size) {
    //     if (cmdline[i] == 0){
    //         end = i
    //         break
    //     }
    // }
    // for (i in 0..cmdline.size) {
    //     if (cmdline[i] == 0){
    //         cmdline[i] = 0x20
    //     }
    // }
    let exe_path = Path(env.getCommandLine()[0])
    let filename = exe_path.fileName

    // main is added to be able to run it just by `cjpm run`
    return if (filename == "cjenv" || filename == "cjsdk" || filename == "main") {
        cjsdk()
    } else {
        forward(filename, env.getCommandLine()[1..])[0]
    }

}

