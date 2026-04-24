/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.argopt.*
import std.core.*
import std.posix.*
import std.regex.*
import std.process.*
import std.process
import std.io.*
import std.fs.*
import std.fs
import std.env
import stdx.net.http.*
import stdx.net.tls.*
import stdx.encoding.json.*

foreign func system(command: CString): Int32

func cjsdk(): Int64 {
    let args = env.getCommandLine()[1..]

    match (args.get(0)) {
        case Some("install") => handleInstall(args[1..])
        case Some("uninstall") => handleUninstall(args[1..])
        case Some("show") => handleShow()
        case Some("default") => handleShorthand("default", args[1])
        case Some("run") => handleRun(args[1..])
        case _ => return handleNone(args)
    }

    return 0
}

func doSelfInstall(path: ?String) {
    let install_path = canonicalize(Path(path ?? binDir().toString()))

    let tools = ["cj", "cjc", "cjpm", "cjdb", "cjfmt", "cjlint", "cjcov", "cjsh", "cjcpl", "cjdoc", "cjprof",
        "cjc-frontend", "LSPServer", "LSPMacroServer"]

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
        copy(cangjie_sdk.join("runtime/lib/linux_x86_64_cjnative/libcangjie-runtime.so"),
            to: install_path.join("libcangjie-runtime.so"), overwrite: true)
        copy(cangjie_sdk.join("runtime/lib/linux_x86_64_cjnative/libsecurec.so"), to: install_path.join("libsecurec.so"),
            overwrite: true)
        copy(cangjie_sdk.join("runtime/lib/linux_x86_64_cjnative/libboundscheck.so"), to: install_path.join("libboundscheck.so"),
            overwrite: true)
    } catch (e: Exception) {}

    for (tool in tools) {
        try {
            fs.remove(install_path.join(tool).toString())
        } catch (e: Exception) {}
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

let nightly_name = Regex("nightly-([0-9]{4})-([0-9]{2})-([0-9]{2})")

func handleInstall(args: Array<String>) {
    // let parsedArgs = ArgOpt(args, "n:", ["--name=", "--dev", "--update", "--help"])
    let parsedArgs = parseArguments(args,
        [Full("name", r'n', OptionalValue), Long("update", NoValue), Full("help", r'h', NoValue)])

    if (parsedArgs.options.get("help").isSome()) {
        println(INSTALL_HELP)
        return
    }

    var url = parsedArgs.nonOptions[0]
    var url_stdx = ""
    // let url = parsedArgs.getUnparseArgs()[parsedArgs.getUnparseArgs().size-1]

    if (url == "self") {
        doSelfInstall(args.get(1))
        return
    }

    let name = if (url.startsWith("nightly")) {
        var name = url
        let u = if (let Some(caps) <- nightly_name.find(url, group: true)) {
            let date = "${caps.matchString(1)}${caps.matchString(2)}${caps.matchString(3)}"
            getNightlyUrl(date, "x64")
        } else if (url == "nightly") {
            let u = getNightlyUrl("", "x64") // get latest
            let tmp = u[0].split(".20").last?[0..6] ?? throw Exception("Error: invalid nightly url")
            name = "nightly-20${tmp[0..2]}-${tmp[2..4]}-${tmp[4..6]}"
            u
        } else {
            eprintln("Error: invalid nightly url, expected format 'nightly-YYYY-MM-DD'")
            return
        }

        url = u[0]
        url_stdx = u[1]

        if (url.isEmpty()) {
            return
        }

        name
    } else {
        parsedArgs.options.get("name") ?? parsedArgs.options.get("n") ?? throw Exception("Error: no name")
    }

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
        if (!downloadFile(url, path)) {
            eprintln("Error: failed to download and extract sdk")
            return
        }
        if (!downloadFile(url_stdx, path)) {
            eprintln("Error: failed to download and extract stdx")
            return
        }
    } else {
        let info = try {
            FileInfo(url)
        } catch (e: Exception) {
            eprintln(e)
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
    }

    if (setDefault) {
        handleShorthand("default", name)
    }

    if (name.startsWith("nightly")) {
        // find the latest nightly
        var latest_nightly = name
        for (e in Directory.readFrom(installDir())) {
            let file_name = e.path.fileName
            if (file_name.startsWith("nightly-") && file_name > latest_nightly) {                
                latest_nightly = file_name
            }
        }
        handleShorthand("nightly", latest_nightly)
    }

    println("Installation successful:")
    println(forward("cjc", ["+${name}", "--version"], pipeOutput: true)[1].split("\n")[0])
}

func downloadFile(url: String, dest: Path): Bool{
    let tmpFile = "tmpfile"

    // let tmp = File.createTemp(".")
    if (process.launch("wget", ["--no-check-certificate", "-O", tmpFile, url]).wait() != 0) {
        eprintln("Error: failed to download")
        remove(dest)
        return false
    }
    try {
        if (url.endsWith(".zip")) {
            if (!exec("unzip", "-o ${tmpFile} -d ${dest}")) {
                eprintln("Error: failed to extract")
                return false
            }
        } else {
            if (!exec("tar", "-xzf ${tmpFile} --overwrite --strip-components=1 -C ${dest}")) {
                eprintln("Error: failed to extract")
                return false
            }
        }
    } finally {
        remove(Path(tmpFile))    
    }
    return true
} 

func getNightlyUrl(date: String, arch: String): (String,String) {
    for (page in 1..10) {

        let clientBuilder = ClientBuilder()
            .tlsConfig(TlsClientConfig())
        
        if (let Some(proxy) <- env.getVariable("HTTP_PROXY").or(env.getVariable("http_proxy"))) {
            clientBuilder.httpProxy(proxy)
            clientBuilder.httpsProxy("")
        } else if (let Some(proxy) <- env.getVariable("HTTPS_PROXY").or(env.getVariable("https_proxy"))) {
            clientBuilder.httpProxy("")
            clientBuilder.httpsProxy(proxy)
        }
            
        let client = clientBuilder.build()

        let request = HttpRequestBuilder()
            .method("GET")
            // official api requires token even for public information, so we are using web api here.
            .url("https://web-api.gitcode.com/api/v2/projects/Cangjie%252Fnightly_build/releases?page=${page}&per_page=50")
            .header("Origin", "https://gitcode.com")
            .header("Referer", "https://gitcode.com/")
            .build()
        
        let response = client.send(request)

        if (response.status != 200) {
            eprintln(response)
            eprintln("Error: failed to fetch releases")
            return ("", "")
        }
        let body = StringReader(response.body).readToEnd()
        var sdk = ""
        var stdx = ""

        // let releases = JsonValue.fromStr(body).asArray().getItems()
        let releases = JsonValue.fromStr(body).asObject().get("content")?.asArray().getItems() ?? return ("", "")
        if (releases.isEmpty()) {
            break
        }
        for (release in releases) {
            let tagName = release.asObject().get("tag_name")?.asString().getValue() ?? continue
            // println("Checking release ${tagName} ")
            if (tagName.contains(date)) {
                for (asset in release.asObject()["assets"].asObject()["links"].asArray().getItems()) {
                // for (asset in release.asObject().get("assets")?.asArray().getItems() ?? continue) {
                    let assetName = asset.asObject().get("name")?.asString().getValue() ?? continue
                    // println("Checking asset ${assetName} for match with date ${date} and arch ${arch}")
                    
                    //todo: support crosscompilation sdk
                    let regex_sdk = Regex("cangjie-sdk-${os}-${arch}-1.*?${date}[0-9]+(\\.1)?\\.tar\\.gz$")
                    let regex_stdx = Regex("cangjie-stdx-${os}-${arch}-1.*?${date}[0-9]+(\\.1)?\\.zip$")
                    if (regex_sdk.matches(assetName)) {
                        // return Some(asset.asObject().get("browser_download_url")?.asString().getValue() ?? continue)
                        sdk = asset.asObject().get("url")?.asString().getValue() ?? continue
                    }
                    if (regex_stdx.matches(assetName)) {
                        // return Some(asset.asObject().get("browser_download_url")?.asString().getValue() ?? continue)
                        stdx = asset.asObject().get("url")?.asString().getValue() ?? continue
                    }
                }
                println("Found nightly release ${tagName} with sdk url ${sdk} and stdx url ${stdx}")
                if (!sdk.isEmpty() && !stdx.isEmpty()) {
                    return (sdk, stdx)
                }
            }
        }
    }
    
    eprintln("Error: no matching nightly build found for date ${date} and arch ${arch}")
    return ("", "")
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

func handleShorthand(from: String, to: String) {
    var path = installDir().join(to)

    let pathdev = installDir().join(to + DEV_SUFFIX)
    if (exists(pathdev) || exists(pathdev)) {
        path = pathdev
    }

    if (!exists(path) && !exists(path)) {
        eprintln("Error: installation under name ${path} not found")
        return
    }

    let linkPath = installDir().join(from)
    if (isLink(linkPath) || exists(linkPath)) {
        try {
            fs.remove(linkPath.toString())
        } catch (e: Exception) {}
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
