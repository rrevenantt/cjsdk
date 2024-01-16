
from std import fs.*
from std import os.*
from std import collection.*

from std import core.*
from std import unittest.*
from std import unittest.testmacro.*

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
            cmdline[i] = b' '
        }
    }
    let exe_path = Path(String.fromUtf8(cmdline.slice(0,end)))
    let filename = exe_path.fileName.getOrThrow()

    // main is added to be able to run it just by `cjpm run
    return if (filename == "cjenv" || filename == "main") {
        cjenv(String.fromUtf8(cmdline))
    } else {
        forward(filename, getArgs())[0]
    }

}

