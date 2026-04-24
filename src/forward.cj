/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.core.*
import std.process.*
import std.process
import std.io.*
import std.fs.*
import std.env

foreign func execvp(command: CString, args: CPointer<CPointer<UInt8>>): Int32

let ENV_SELECT_SDK = "CJ_DEFAULT_SDK"
@When[os == "Windows"]
let os = "windows"
@When[os == "Linux"]
let os = "linux"

@When[os != "Windows"]
func getArch(): String {
    let (rc, stdout, _) = process.executeWithOutput("arch", [])
    if (rc != 0) {
        throw Exception("unknown platform")
    }

    String.fromUtf8(stdout).trimAscii()
}

@When[os == "Windows"]
func getArch(): String {
    "x86_64"
}

func getTarget(): String {
    "${os}_${getArch()}_cjnative"
}


func forward(exec_name: String, args: Array<String>, pipeOutput!: Bool = false): (Int64, String) {
    let orig_path_env = env.getVariable("PATH") ?? ""
    let orig_ld_env = env.getVariable("LD_LIBRARY_PATH") ?? ""
    
    let proc = forwardSpawn(exec_name, args, pipeOutput: pipeOutput) ?? return (-1, "")

    let output = StringReader(proc.stdOutPipe).readToEnd() + StringReader(proc.stdErrPipe).readToEnd()
    env.setVariable("PATH", orig_path_env)
    env.setVariable("LD_LIBRARY_PATH", orig_ld_env)
    return (proc.wait(), output)
}

func forwardSpawn(exec_name: String, args: Array<String>, pipeOutput!: Bool = false, pipeStdIn!: Bool = false): ?SubProcess {
    var version = "default"
    var forward_args = args
    if (let Some(true) <- args.get(0)?.startsWith("+")) {
        version = args[0][1..]
        forward_args = args[1..]
    } else if (let Some(v) <- env.getVariable(ENV_SELECT_SDK)) {
        if (!v.isEmpty()) {
            version = v
        }
    }

    let path = installDir().join(version).toString()
    let path_dev = installDir().join(version + DEV_SUFFIX).toString()

    let orig_path_env = env.getVariable("PATH") ?? ""
    let orig_ld_env = env.getVariable("LD_LIBRARY_PATH") ?? ""

    var target = "${os}_${getArch()}_llvm"
    if (!exists("${path}/runtime/lib/${target}") && !exists("${path_dev}/cangjie/output/runtime/lib/${target}")) {
        target = getTarget()
    }

    if (exists(path)) {
        env.setVariable("CANGJIE_HOME", path)
        let stdx = "${path}/${target}/static/stdx/"
        env.setVariable("CANGJIE_STDX_PATH", stdx)
        env.setVariable("LD_LIBRARY_PATH",
            "${stdx}:${path}/tools/lib:${path}/lib/linux_x86_64_cjnative/:${path}/runtime/lib/${target}/:${path}/third_party/llvm/lldb/lib/:${orig_ld_env}")
        env.setVariable("CANGJIE_LD_LIBRARY_PATH",
            "${path}/lib/linux_x86_64_cjnative/:${path}/runtime/lib/${target}/:${path}/third_party/llvm/lldb/lib/")
        env.setVariable("PATH", "${path}/bin:${path}/tools/bin:${path}/third_party/llvm/bin:${orig_path_env}")
    } else {
        eprintln("Error: cangjie installation with name ${version} does not exist")
        return None
    }
    if (pipeOutput) {
        let proc = process.launch(
            exec_name,
            forward_args,
            stdIn: if (pipeStdIn) {
                Pipe
            } else {
                Inherit
            },
            stdOut: if (pipeOutput) {
                Pipe
            } else {
                Inherit
            },
            stdErr: if (pipeOutput) {
                Pipe
            } else {
                Inherit
            },
        )

        return proc
    } else {
        unsafe {
            let name = LibC.mallocCString(exec_name)
            let argsArr = LibC.malloc<CPointer<UInt8>>(count: forward_args.size + 3)
            argsArr.write(0, LibC.mallocCString(exec_name).getChars())
            for (i in 0..forward_args.size) {
                let cArg = LibC.mallocCString(forward_args[i])
                argsArr.write(i + 1, cArg.getChars())
            }
            argsArr.write(forward_args.size + 1, CPointer())

            let x = execvp(name, argsArr)
            eprintln("cjsdk forwarding failed\n errno ${unsafe { CJ_FS_ErrnoGet() }}")
            return None
        }
    }
}
