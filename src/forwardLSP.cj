/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.core.*
import std.sync.*
import std.process.*
import std.io.*

func forwardLSPServer(args: Array<String>): Int64 {
    let proc = forwardSpawn("LSPServer", args, pipeOutput: true, pipeStdIn: true) ?? return -1

    let stdinPipe = proc.stdInPipe
    let stdoutPipe = proc.stdOutPipe

    // These intentionally use deprecated APIs to avoid buffering issues. 
    let clientIn = Process.current.stdIn
    let clientOut = Process.current.stdOut

    let running = AtomicBool(true)

    let stdinFut = spawn {
        let buf = Array<Byte>(4096, repeat: 0)
        while (running.load()) {
            let n = clientIn.read(buf)
            if (n <= 0) {
                break
            }
            var str = String.fromUtf8(buf[..n])
            str = str.replace("\"languageId\":\"plaintext\",\"version\":0",
                "\"languageId\":\"Cangjie\"  ,\"version\":1")

            try {
                stdinPipe.write(str.toArray())
                stdinPipe.flush()
            } catch (e: Exception) {
                break
            }
        }
    }

    let buf = Array<Byte>(4096, repeat: 0)
    while (true) {
        let n = stdoutPipe.read(buf)
        if (n <= 0) {
            break
        }
        clientOut.write(buf[..n])
        clientOut.flush()
    }

    running.store(false)
    stdinFut.get()

    return proc.wait()
}