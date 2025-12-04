package cjsdk

import std.argopt.*
import std.core.*
import std.time.*
import std.sync.*
import std.posix.*
import std.process.*
import std.io.*
import std.fs.*


foreign func execvp(command: CString, args: CPointer<CPointer<UInt8>>): Int32

let ENV_SELECT_SDK = "CJ_DEFAULT_SDK"

@When[os=="Windows"]
let os = "windows"

@When[os=="Linux"]
let os = "linux"

@When[os=="Linux" || os=="HarmonyOS"]
func getArch(): String {
    let (rc, stdout, _) = Process.runOutput("arch",[])
    if (rc != 0) { throw Exception("unknown platform") }

    String.fromUtf8(stdout).trimAscii()
}

@When[os=="Windows"]
func getArch(): String {
    "x86_64"
}

func forward(exec_name: String, args: Array<String>, pipeOutput!: Bool = false): (Int64, String) {
    var version = "default"
    var forward_args = args
    if (let Some(true) <- args.get(0)?.startsWith("+")){
       version = args[0][1..]
       forward_args = args[1..]
    } else if (let Some(v) <- Process.current.getEnv(ENV_SELECT_SDK)) {
        if (!v.isEmpty()) {
            version = v
        }
    }

    let path = installDir().join(version).toString()
    let path_dev = installDir().join(version + DEV_SUFFIX).toString()


    let orig_path_env = Process.current.getEnv("PATH") ?? ""
    let orig_ld_env = Process.current.getEnv("LD_LIBRARY_PATH") ?? ""


    var target = "${os}_${getArch()}_llvm"
    if (!exists("${path}/runtime/lib/${target}") && !exists("${path_dev}/cangjie/output/runtime/lib/${target}")){
        target = "${os}_${getArch()}_cjnative"
    }

    if (exists(path)){
        // println("forawrd to ${path} and ${target}")
        Process.current.setEnv("CANGJIE_HOME", path)
        let stdx = "${path}/${target}/dynamic/stdx/"
        Process.current.setEnv("CANGJIE_STDX_PATH", stdx)
        Process.current.setEnv("LD_LIBRARY_PATH","${stdx}:${path}/lib/linux_x86_64_jet:${path}/runtime/lib/${target}:${path}/third_party/llvm/lldb/lib:${orig_ld_env}")
        Process.current.setEnv("CANGJIE_LD_LIBRARY_PATH","${path}/lib/linux_x86_64_jet:${path}/runtime/lib/${target}:${path}/third_party/llvm/lldb/lib")
        Process.current.setEnv("PATH", "${path}/bin:${path}/tools/bin:${orig_path_env}")
    } else if (exists(path_dev)) {
        // println("forawrd to ${path_dev}")
        Process.current.setEnv("WORKSPACE", path_dev)
        Process.current.setEnv("CANGJIE_HOME", "${path_dev}/cangjie/output")
        Process.current.setEnv("CANGJIE_STDX_PATH", "${path_dev}/cangjie/third_party/stdx/target/${target}/static/stdx/")
        Process.current.setEnv("LD_LIBRARY_PATH","${path_dev}/cangjie/output/runtime/lib/${target}:${path_dev}/cangjie/output/third_party/llvm/lldb/lib:${orig_ld_env}")
        Process.current.setEnv("CANGJIE_LD_LIBRARY_PATH","${path_dev}/cangjie/output/runtime/lib/${target}:${path_dev}/cangjie/output/third_party/llvm/lldb/lib")
        Process.current.setEnv("PATH", "${path_dev}/cangjie/output/bin:${path_dev}/tools/cpm/output:${path_dev}/tools/cpm/output:${orig_path_env}")
    } else {
        eprintln("Error: cangjie installation with name ${version} does not exist")
        return (1,"")
    }
    if (pipeOutput) {
        let proc = Process.start(
            exec_name,
            forward_args,
            stdIn: Inherit,
            stdOut: if (pipeOutput) { Pipe } else { Inherit },
            stdErr: if (pipeOutput) { Pipe } else { Inherit },
        )

        let output = StringReader(proc.stdOut).readToEnd() + StringReader(proc.stdErr).readToEnd()

        Process.current.setEnv("PATH",orig_path_env)
        Process.current.setEnv("LD_LIBRARY_PATH",orig_ld_env)

        return (proc.wait(), output)
    } else {
        unsafe {
            let name = LibC.mallocCString(exec_name)
            let argsArr = LibC.malloc<CPointer<UInt8>>(count: forward_args.size+3)
            argsArr.write(0, LibC.mallocCString(exec_name).getChars())
            for (i in 0..forward_args.size) {
                let cArg = LibC.mallocCString(forward_args[i])
                argsArr.write(i+1, cArg.getChars())
            }
            argsArr.write(forward_args.size+1, CPointer())

            let x = execvp(name, argsArr)
            println("cjsdk forwarding failed\n errno ${unsafe { CJ_FS_ErrnoGet() } }")
            (Int64(x),"")
        }
    }
}


