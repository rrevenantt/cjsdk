package cjsdk

import std.argopt.*
import std.core.*
import std.time.*
import std.sync.*
import std.os.posix.*
import std.os.process.*
import std.io.*
import std.os.*
import std.fs.*

foreign func execvp(command: CString, args: CPointer<CPointer<UInt8>>): Int32

let ENV_SELECT_SDK = "CJ_DEFAULT_SDK"

func forward(exec_name: String, args: Array<String>, pipeOutput!: Bool = false): (Int64, String){
    var version = "default"
    var forward_args = args
    if (let Some(true) <- args.get(0)?.startsWith("+")){
       version = args[0].trimLeft("+")
       forward_args = args[1..]
    } else if (let Some(v) <- getEnv(ENV_SELECT_SDK)) {
        if (!v.isEmpty()) {
            version = v
        }
    }

    let path = installDir().join(version).toString()
    let path_dev = installDir().join(version + DEV_SUFFIX).toString()


    let orig_path_env = getEnv("PATH") ?? ""
    let orig_ld_env = getEnv("LD_LIBRARY_PATH") ?? ""
    if (Directory.exists(path)){
        // println("forawrd to ${path}")
        setEnv("CANGJIE_HOME", path)
        setEnv("LD_LIBRARY_PATH","${orig_ld_env}:${path}/lib/linux_x86_64_jet:${path}/runtime/lib/linux_x86_64_llvm:${path}/third_party/llvm/lldb/lib")
        setEnv("PATH", "${path}/bin:${path}/tools/bin:${orig_path_env}")
    } else if (Directory.exists(path_dev)) {
        // println("forawrd to ${path_dev}")
        setEnv("WORKSPACE", path_dev)
        setEnv("LD_LIBRARY_PATH","${orig_ld_env}:${path_dev}/cangjie/output/runtime/lib/linux_x86_64_llvm:${path_dev}/cangjie/output/third_party/llvm/lldb/lib")
        setEnv("PATH", "${path_dev}/cangjie/output/bin:${path_dev}/tools/cpm/output:${path_dev}/tools/cpm/output:${orig_path_env}")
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

        setEnv("PATH",orig_path_env)
        setEnv("LD_LIBRARY_PATH",orig_ld_env)

        return (proc.wait(), output)
    } else {
    //     // todo proper exec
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


