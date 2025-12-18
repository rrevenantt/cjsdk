/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.argopt.*
import std.core.*
import std.posix.*
import std.process.*
import std.process
import std.io.*
import std.fs.*
import std.fs
import std.env

foreign func system(command: CString): Int32

func cjsdk(): Int64 {
    let args = env.getCommandLine()[1..]

    match (args.get(0)) {
        case Some("install") => handleInstall(args[1..])
        case Some("uninstall") => handleUninstall(args[1..])
        case Some("show") => handleShow()
        case Some("default") => handleDefault(args[1..])
        case Some("run") => handleRun(args[1..])
        case _ => return handleNone(args)
    }

    return 0
}

func doSelfInstall(path: ?String) {
    let install_path = canonicalize(Path(path ?? binDir().toString()))

    let tools = ["cj", "cjc", "cjpm", "cjdb", "cjfmt", "cjlint", "cjcov", "cjsh", "cjcpl", "cjdoc", "cjprof",
        "cjc-frontend"]

    let self_path = canonicalize(Path(env.getCommandLine()[0]))

    if (self_path.parent == install_path) {
        eprintln("Error: already running from install path")
        return
    }

    if (self_path.fileName != "cjsdk" && self_path.fileName != "cjenv" && self_path.fileName != "main") {
        eprintln("Error: should be called on cjsdk")
    }

    if (!exists(install_path)) {
        Directory.create(install_path, recursive: true)
    }
    try {
        remove(install_path.join("cjsdk"))
    } catch (e: Exception) {}
    copy(self_path, to: install_path.join("cjsdk"), overwrite: true)

    let cangjie_sdk = Path(env.getVariable("CANGJIE_HOME").getOrThrow())
    try {
        copy(cangjie_sdk.join("runtime/lib/linux_x86_64_llvm/libcangjie-runtime.so"),
            to: install_path.join("libcangjie-runtime.so"), overwrite: true)
        copy(cangjie_sdk.join("runtime/lib/linux_x86_64_llvm/libsecurec.so"), to: install_path.join("libsecurec.so"),
            overwrite: true)
        copy(cangjie_sdk.join("runtime/lib/linux_x86_64_llvm/libboundscheck.so"), to: install_path.join("libsecurec.so"),
            overwrite: true)
    } catch (e: Exception) {}

    for (tool in tools) {
        fs.remove(install_path.join(tool).toString())
        try {
            SymbolicLink.create(install_path.join(tool).toString(),
                to: canonicalize(install_path.join("cjsdk")).toString())
        } catch (e: FSException) {
            eprintln("Error while installing, ${e}")
        }
    }

    if (execWithOutput("which", "cjsdk")[0] == false && path == None) {
        println("Warning: ${binDir()} is not in $PATH. Please restart your shell.")
    }

    println("Cangjie version mananger successfully installed to ${install_path}")
}

// func appendToRcFile(home_path: String){
//     let path = if (Path(home_path).isAbsolute()) {
//         Path(home_path)
//     } else {
//         Path(Process.current.getEnv("HOME").getOrThrow()).join(home_path)
//     }
//     if (exists(path)){
//         File(path, OpenOption.Append).write("\nsource ".toArray())
//     }
// }

const DEV_SUFFIX = "|dev"

extend<T> Option<T> {
    func or(other: Option<T>): Option<T> {
        if (this.isSome()) {
            this
        } else {
            other
        }
    }
}

let USAGE_MESSAGE = """
Cangjie SDK Version manager.

Usage:
  cjsdk [subcommand] [option]
  <cangjie tool> +<version> [tool options]

Available subcommands:
  install          Install Cangjie SDK
  uninstall        Uninstall Cangjie SDK
  show             Show installed versions of Cangjie SDK
  default          Manage default Cangjie SDK version
  run              Execute command under selected Cangjie SDK version

Available options:
  -h, --help       help for cjsdk
  --version        version for cjsdk
"""
let VERSION = "0.0.1"

func handleNone(args: Array<String>) {
    // let parsedArgs = ArgOpt(args, "h:", ["--help", "--version"])
    let parsedArgs = parseArguments(args, [Long("version", NoValue), Full("help", r'h', NoValue)])
    var help = parsedArgs.options.get("help").or(parsedArgs.options.get("h"))
    var version = parsedArgs.options.get("version")
    if (help.isSome()) {
        println(USAGE_MESSAGE)
        return 0
    }

    if (version.isSome()) {
        println("Cangjie SDK Version manager ${VERSION}")
    }

    return 1
}

let RUN_HELP = """
Run command under selected Cangjie SDK

Usage:
  cjsdk run +<version> [options] [command]

Available options:
  --help           help for cjsdk
"""

func handleRun(args: Array<String>) {
    if (args.get(0) == "--help" || args.get(1) == "--help") {
        println(RUN_HELP)
        return
    }

    if (args[0].startsWith("+")) {
        let tmp = args[0]
        args[0] = args[1]
        args[1] = tmp
    }
    forward(args[0], args[1..])
}

// todo when installing newer version suggest

let INSTALL_HELP = """
Install Cangjie SDK

Usage:
  cjsdk install [options] <url>

Supported url forms:
  self [path]    Install cjsdk into the system. Default installation path is `$HOME/.local/bin`
  http.*         Download and install Cangjie SDK from corresponding url
  <local path>   Make existing Cangjie SDK available through cjsdk

Available options:
  --name=<version-name>   Name used to identify installed version
  --update         Overwrite previous SDK under the same name
  --help           help for cjsdk
"""

func handleInstall(args: Array<String>) {
    // let parsedArgs = ArgOpt(args, "n:", ["--name=", "--dev", "--update", "--help"])
    let parsedArgs = parseArguments(args,
        [Full("name", r'n', OptionalValue), Long("update", NoValue), Full("help", r'h', NoValue)])

    if (parsedArgs.options.get("help").isSome()) {
        println(INSTALL_HELP)
        return
    }

    let url = parsedArgs.nonOptions[0]
    // let url = parsedArgs.getUnparseArgs()[parsedArgs.getUnparseArgs().size-1]

    if (url == "self") {
        doSelfInstall(args.get(1))
        return
    }

    var name = parsedArgs.options.get("name") ?? parsedArgs.options.get("n") ?? throw Exception("Error: no name")

    let configDir = installDir()
    let setDefault = Directory.isEmpty(configDir)
    if (!exists(configDir)) {
        Directory.create(configDir)
    }

    let path = configDir.join(name)
    if (url.startsWith("http")) {
        if (!exists(path)) {
            Directory.create(path)
        } else if (parsedArgs.options.get("update").isNone()) {
            eprintln("Error: installation under name ${name} already exists")
            return
        }
        let tmpFile = configDir.join("tmpfile")
        if (process.launch("wget", ["--no-check-certificate", "-O", tmpFile.toString(), url]).wait() != 0) {
            eprintln("Error: failed to download")
            remove(path)
            return
        }
        if (!exec("tar", "-xf ${tmpFile} --overwrite --strip-components=1 -C ${path}")) {
            eprintln("Error: failed to extract")
            return
        }
        remove(tmpFile)
        return
    }

    let info = try {
        FileInfo(url)
    } catch (_: Exception) {
        eprintln("Error: invalid path specified")
        return
    }
    if (info.isRegular()) {
        if (!exists(path)) {
            Directory.create(path)
        }
        if (!exec("tar", "-xf ${url} --overwrite --strip-components=1 -C ${path}")) {
            eprintln("Error: failed to extract '-xf ${url} --overwrite --strip-components=1 -C ${path}' ")
            return
        }
    } else {
        if (!exec("ln", "-s ${info.path} ${path}")) {
            eprintln("Error: failed to install")
            return
        }
    }

    if (setDefault) {
        handleDefault([name])
    }

    println("Installation successful:")
    println(forward("cjc", ["+${name}", "--version"], pipeOutput: true)[1].split("\n")[0])
}

foreign func CJ_FS_IsLink(path: CString): Int8

func isLink(path: Path): Bool {
    unsafe {
        let pathStr = path.toString()
        let cPath = LibC.mallocCString(pathStr)
        let result = CJ_FS_IsLink(cPath)
        LibC.free(cPath)
        return result == 1
    }
}

func handleUninstall(args: Array<String>) {
    let path = installDir().join(args[0])

    if (isLink(path)) {
        fs.remove(path.toString())
        return
    }
    try {
        if (FileInfo(path).isDirectory()) {
            remove(path, recursive: true)
        }
    } catch (e: FSException) {
        eprintln("Error: no target with name ${args[0]} was installed")
    }
}

func handleShow() {
    println("Installed versons:")
    for (e in Directory.readFrom(installDir())) {
        let file_name = e.path.fileName

        let prefix_len = file_name.indexOf("|") ?? file_name.size
        let target_name = file_name[0..prefix_len]

        let (rc, output) = forward("cjc", ["+${target_name}", "--version"], pipeOutput: true)

        let targetPath = if (e.isSymbolicLink()) {
            SymbolicLink.readFrom(e.path)
        } else {
            e.path
        }

        if (target_name == "default") {
            let result = targetPath.fileName
            // todo: needs sybolic target only one level of depth
            print("default= ${result}:")
        } else {
            print("${target_name}: ")
        }

        if (rc == 0) {
            println("${output.split("\n")[0]}")
        } else {
            println("Error ${output}")
        }

        println("    path: ${targetPath}")
    }

    if (let Some(v) <- env.getVariable(ENV_SELECT_SDK)) {
        print("${ENV_SELECT_SDK} = ${v}: ")
        let (rc, output) = forward("cjc", ["+${v}", "--version"], pipeOutput: true)
        if (rc == 0) {
            println("${output.split("\n")[0]}")
        } else {
            println("Error ${output}")
        }
    }
}

func binDir(): Path {
    let path = Path(env.getVariable("HOME").getOrThrow()).join(".local").join("bin")
    if (!exists(path)) {
        Directory.create(path, recursive: true)
    }
    path
}

func installDir(): Path {
    let path = Path(env.getVariable("HOME").getOrThrow()).join(".cjpm").join("toolchains")
    if (!exists(path)) {
        Directory.create(path, recursive: true)
    }
    path
}

func handleDefault(args: Array<String>) {
    var path = installDir().join(args[0])

    let pathdev = installDir().join(args[0] + DEV_SUFFIX)
    if (exists(pathdev) || exists(pathdev)) {
        path = pathdev
    }

    if (!exists(path) && !exists(path)) {
        eprintln("Error: installation under name ${path} not found")
        return
    }

    let linkPath = installDir().join("default")
    if (isLink(linkPath)) {
        fs.remove(linkPath.toString())
    }
    if (!exec("ln", "-sf ${path} ${linkPath}")) {
        eprintln("Error: ln -sf ${path} ${linkPath} failed")
    }
}

// Execute command, and print the output indirectly.
public func exec(command: String, args: String): Bool {
    let (success, output) = execWithOutput(command, args)

    if (!success) {
        eprintln(output)
    }

    success
}

foreign func CJ_FS_ErrnoGet(): Int32

// Execute the command and store the output.
public func execWithOutput(command: String, args: String): (Bool, String) {
    let proc = process.launch(
        command,
        args.split(" "),
        stdOut: ProcessRedirect.Pipe,
        stdIn: ProcessRedirect.Pipe,
        stdErr: ProcessRedirect.Pipe,
    )

    // let output = StringReader(proc.stdErr).readToEnd()
    let (rc, out, err) = proc.waitOutput()

    (rc == 0, String.fromUtf8(out) + String.fromUtf8(err))
}
