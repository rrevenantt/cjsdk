from std import argopt.*
from std import core.*
from std import time.*
from std import sync.*
from std import os.posix.*
from std import os.process.*
from std import io.*

foreign func system(command: CString): Int32

func cjenv(cmdline: String): Int64{

    let args = getArgs()

    match (args.get(0)){
        case Some("install") => handleInstall(cmdline,args[1..])
        case Some("uninstall") => handleUninstall(args[1..])
        case Some("show") => handleShow()
        case Some("default") => handleDefault(args[1..])
        case Some("run") => handleRun(args[1..])
        case a =>
            eprintln("Unknown command: ${a}")
            return 1
    }

    return 0
}

func doSelfInstall(cmdline: String, path: ?String){
    let install_path = Path(path ?? binDir().toString()).toCanonical()

    let tools = ["cj", "cjc", "cjpm", "cjdb", "cjfmt", "cjlint", "cjcov", "cjsh"]

    let self_path = Path(cmdline.split(" ")[0]).toCanonical()

    if (self_path.directoryName == install_path) {
        eprintln("Error: already running from install path")
        return
    }

    if (self_path.fileName != Some("cjenv") && self_path.fileName != Some("main")){
        eprintln("Error: should be called on cjenv")
    }

    if (!Directory.exists(install_path)) {
        Directory.create(install_path, recursive: true)
    }
    File.delete(install_path.join("cjenv"))
    File.copy(self_path, install_path.join("cjenv"), true)

    let cangjie_sdk = Path(getEnv("CANGJIE_HOME").getOrThrow())
    File.copy(cangjie_sdk.join("runtime/lib/linux_x86_64_llvm/libcangjie-runtime.so"), install_path.join("libcangjie-runtime.so"), true)
    File.copy(cangjie_sdk.join("runtime/lib/linux_x86_64_llvm/libsecurec.so"), install_path.join("libsecurec.so"), true)

    for (tool in tools){
        unlink(install_path.join(tool).toString())
        if (symlink(install_path.join("cjenv").toCanonical().toString(), install_path.join(tool).toString()) != 0){
            eprintln("Error while installing")
        }
    }

    if (execWithOutput("which", "cjenv")[0] == false && path==None){
        println("Warning: ${binDir()} is not in $PATH. Please restart your shell.")
    }

    println("Cangjie version mananger successfully installed to ${install_path}")
}

// func appendToRcFile(home_path: String){
//     let path = if (Path(home_path).isAbsolute()) {
//         Path(home_path)
//     } else {
//         Path(getEnv("HOME").getOrThrow()).join(home_path)
//     }
//     if (File.exists(path)){
//         File(path, OpenOption.Append).write("\nsource ".toArray())
//     }
// }

const DEV_SUFFIX = "|dev"

func handleRun(args: Array<String>){
    if (args[0].startsWith("+")) {
        let tmp = args[0]
        args[0] = args[1]
        args[1] = tmp
    }
    forward(args[0],args[1..])
}

// todo when installing newer version suggest

func handleInstall(cmdline: String, args: Array<String>){
    let parsedArgs = ArgOpt(args, "n:", ["--name=", "--dev"])
    let url = parsedArgs.getUnparseArgs()[0]
    // let url = parsedArgs.getUnparseArgs()[parsedArgs.getUnparseArgs().size-1]

    if (url == "self"){
        doSelfInstall(cmdline, args.get(1))
        return
    }

    var name = parsedArgs.getArg("name") ?? parsedArgs.getArg("n") ?? throw Exception("Error: no name")

    let configDir = installDir()
    if (!Directory.exists(configDir)){
        Directory.create(configDir)
    }

    if (parsedArgs.getArg("dev").isSome()) {
        name = name + DEV_SUFFIX
    }

    let path = configDir.join(name)
    if (url.startsWith("http")) {

        if (!Directory.exists(path)){
            Directory.create(path)
        } else {
            eprintln("Error: installation under name ${name} already exists")
            return
        }
        let tmpFile = configDir.join("tmpfile")
        // let wgetRc =
        if (Process.start("wget", ["--no-check-certificate", "-O", tmpFile.toString(), url]).wait() != 0){
            eprintln("Error: failed to download")
            Directory.delete(path)
            return
        }
        if (!exec("tar", "-xf ${tmpFile} --strip-components=1 -C ${path}")){
            eprintln("Error: failed to extract")
            return
        }
        File.delete(tmpFile)
    } else {
        try {
            FileInfo(path)
            // eprintln("Error: installation with name ${name} already exists")
            // return
        } catch (_: Exception) {
            eprintln("Error: invalid path specified")
            return
        }

        if (!exec("ln", "-s ${url} ${path}")){
            eprintln("Error: failed to install")
            return
        }
    }
    println("Installation successful:")
    println(forward("cjc", ["+${name}", "--version"], pipeOutput: true)[1].split("\n")[0])
}

foreign func CJ_FS_IsLink(path: CString): Int8

func isLink(path: Path): Bool{
    unsafe {
        let pathStr = path.toString()
        let cPath = LibC.mallocCString(pathStr)
        let result = CJ_FS_IsLink(cPath)
        LibC.free(cPath)
        return result == 1
    }
}

func handleUninstall(args: Array<String>){
    let path = installDir().join(args[0])



    if (isLink(path)) {
        unlink(path.toString())
        return
    }
    try {
        if (FileInfo(path).isDirectory()){
            Directory.delete(path, recursive: true)
        }
    } catch (e: FSException) {
        eprintln("Error: no target with name ${args[0]} was installed")
    }
}

func handleShow(){
    println("Installed versons:")
    for (e in Directory(installDir()).iterator()){

        let file_name =
            e.path.fileName.getOrThrow({ => Exception("Invalid folder structure") })

        let prefix_len = file_name.indexOf(b'|') ?? file_name.size
        let target_name = file_name[0..prefix_len]

        let (rc, output) = forward("cjc", ["+${target_name}", "--version"], pipeOutput: true)


        if (target_name == "default") {
            let result = e.symbolicLinkTarget.getOrThrow().fileName
            // todo: needs sybolic target only one level of depth
            print("default: ${result}")
        } else {
            print("${target_name}: ")
        }

        if (rc == 0) {
            println("${output.split("\n")[0]}")
        } else {
            println("Error ${output}")
        }

        println("    path: ${e.symbolicLinkTarget ?? e.path}")

    }

    if (let Some(v) <- getEnv(ENV_SELECT_SDK)) {
        print("${ENV_SELECT_SDK} = ${v}: ")
        let (rc, output) = forward("cjc", ["+${v}", "--version"], pipeOutput: true)
        if (rc == 0) {
            println("${output.split("\n")[0]}")
        } else {
            println("Error ${output}")
        }
    }
}

func binDir(): Path{
    let path = Path(getEnv("HOME").getOrThrow()).join(".local").join("bin")
    if (!Directory.exists(path)){
        Directory.create(path, recursive: true)
    }
    path
}


func installDir(): Path{
    let path = Path(getEnv("HOME").getOrThrow()).join(".cjpm").join("toolchains")
    if (!Directory.exists(path)){
        Directory.create(path, recursive: true)
    }
    path
}

func handleDefault(args: Array<String>){
    let path = installDir().join(args[0])
    if (!Directory.exists(path) && !File.exists(path)){
        eprintln("Error: installation under such name not found")
        return
    }


    let linkPath = installDir().join("default")
    if (isLink(linkPath)) {
        unlink(linkPath.toString())
    }
    if (!exec("ln", "-sf ${path} ${linkPath}")){
        eprintln("Error: ln -sf ${path} ${linkPath} failed")
    }
}

// Execute command, and print the output indirectly.
public func exec(command: String,args: String): Bool {
    // println("Invoking ${command}")
    let (success,output) = execWithOutput(command, args)

    if (!success) {
        eprintln(output)
    }

    success
}

let O_NONBLOCK: Int32 = 2048
let F_SETFL: Int32 = 4
let EWOULDBLOCK: Int32 = 11

foreign func popen(command: CString, permission: CString): CPointer<Unit>
foreign func pclose(file: CPointer<Unit>): Int32
foreign func feof(stream: CPointer<Unit>): IntNative
foreign func fgetc(stream: CPointer<Unit>): Int32
foreign func CJ_FS_ErrnoGet(): Int32
foreign func read(fd: Int32, bug:  CPointer<UInt8>, count: UIntNative): Int32
foreign func fileno(arg: CPointer<Unit>): Int32
foreign func fcntl(fd: Int32, f1: Int32, f2: Int32): Int32

// Execute the command and store the output.
public func execWithOutput(command: String, args: String, timeout!: Duration = Duration.Max): (Bool, String) {

    let proc = Process.start(
        command,
        args.split(" "),
        stdOut: ProcessRedirect.Pipe,
        stdIn: ProcessRedirect.Pipe,
        stdErr: ProcessRedirect.Pipe,
    )

    // let output = StringReader(proc.stdErr).readToEnd()
    let (rc,out,err) = proc.waitOutput()

    (rc == 0, String.fromUtf8(out)+String.fromUtf8(err))
    // var cCommand = unsafe { LibC.mallocCString(command) }
    // let permission = unsafe { LibC.mallocCString("r") }
    // let fstream: CPointer<Unit> = unsafe{ popen(cCommand, permission) }
    // unsafe {
    //     LibC.free(cCommand)
    //     LibC.free(permission)
    // }
    // if (fstream.isNull()) {
    //     return (false, "")
    // }

    // var output: StringBuilder = StringBuilder()

    // //get file descriptor from FILE*
    // let fd = unsafe { fileno(fstream) }

    // // set file descriptor to nonblocking mode so that read returns immediately even if no data available
    // unsafe { fcntl(fd, F_SETFL, O_NONBLOCK) }

    // var buffer = LibC.malloc<UInt8>(count: 1)

    // let time = DateTime.now()
    // while (true) {
    //     var readn: Int32 = unsafe { read(fd, buffer, 1) }
    //     if (readn < 0 ) {
    //         let errno = unsafe { CJ_FS_ErrnoGet() }
    //         if (errno == EWOULDBLOCK) {
    //             if ((DateTime.now() - time) > timeout) {
    //                 unsafe { LibC.free(buffer) }
    //                 return (false, "Timeout")
    //             }
    //             sleep(Duration.millisecond)
    //             continue
    //         }
    //         break
    //     }
    //     // zero return means EOF
    //     if (readn == 0){
    //         break
    //     }
    //     let data = unsafe { buffer.read() }
    //     unsafe {
    //         output.appendFromUtf8Unchecked(Array<UInt8>(1, item: data))
    //     }
    // }
    // unsafe { LibC.free(buffer) }
    // let rc: Int32 = unsafe{ pclose(fstream) }
    // return (rc == 0, output.toString())
}