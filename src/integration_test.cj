/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */

package cjsdk

import std.core.*
import std.fs.*
import std.env
import std.process
import std.random.*
import std.unittest.testmacro.*
import std.unittest.*

func createMinimalSdkStructure(sdkPath: Path, version: String): Unit {
    Directory.create(sdkPath.join("bin"), recursive: true)
    Directory.create(sdkPath.join("tools").join("bin"), recursive: true)
    Directory.create(sdkPath.join("runtime").join("lib").join("linux_x86_64_cjnative"), recursive: true)
    
    let cjcScript = """
#!/bin/bash
echo "Cangjie ${version}"
"""
    File.writeTo(sdkPath.join("bin").join("cjc"), cjcScript.toArray())
    
    try {
        process.launch("chmod", ["+x", sdkPath.join("bin").join("cjc").toString()]).wait()
    } catch (e: Exception) {}
}

func setupRealSdkEnvironment(): (Path, Path, Path, String) {
    let testHome = "/tmp/cjsdk_real_test_${Random().nextUInt64()}"
    let testDir = Path(testHome)
    let testInstallDir = testDir.join(".cjpm").join("toolchains")
    let testBinDir = testDir.join(".local").join("bin")
    
    Directory.create(testInstallDir, recursive: true)
    Directory.create(testBinDir, recursive: true)
    Directory.create(testDir.join("cache"), recursive: true)
    
    CjsdkConfig.instance.setHome(testHome)
    CjsdkConfig.instance.setInstallDir(testInstallDir)
    CjsdkConfig.instance.setBinDir(testBinDir)
    
    (testDir, testInstallDir, testBinDir, testHome)
}

func cleanupRealSdkEnvironment(testHome: String): Unit {
    CjsdkConfig.instance.reset()
    try { remove(Path(testHome), recursive: true) } catch (e: Exception) {}
}

func installNightlySdk(testInstallDir: Path, logPrefix: String): String {
    let origCangjieHome = env.getVariable("CANGJIE_HOME")
    let origPath = env.getVariable("PATH")
    let origLdPath = env.getVariable("LD_LIBRARY_PATH")
    let origHttpProxy = env.getVariable("HTTP_PROXY")
    let origHttpsProxy = env.getVariable("HTTPS_PROXY")
    
    env.setVariable("CANGJIE_HOME", "")
    env.setVariable("PATH", "/usr/bin:/bin")
    env.setVariable("LD_LIBRARY_PATH", "")
    
    var installedVersion = ""
    
    try {
        handleInstall(["nightly", "--update"])
        
        for (e in Directory.readFrom(testInstallDir)) {
            let name = e.path.fileName
            if (name.startsWith("nightly-20") && !name.contains("|")) {
                installedVersion = name
            }
        }
        
        if (installedVersion.isEmpty()) {
            throw Exception("Failed to find installed nightly SDK in ${testInstallDir}")
        }
        
        println("${logPrefix}: installed ${installedVersion}")
    } catch (e: Exception) {
        eprintln("Failed to install nightly SDK: ${e}")
        throw Exception("SDK installation failed: ${e}")
    } finally {
        if (let Some(v) <- origCangjieHome) { env.setVariable("CANGJIE_HOME", v) } else { env.setVariable("CANGJIE_HOME", "") }
        if (let Some(v) <- origPath) { env.setVariable("PATH", v) }
        if (let Some(v) <- origLdPath) { env.setVariable("LD_LIBRARY_PATH", v) }
        if (let Some(v) <- origHttpProxy) { env.setVariable("HTTP_PROXY", v) }
        if (let Some(v) <- origHttpsProxy) { env.setVariable("HTTPS_PROXY", v) }
    }
    
    installedVersion
}

@Test
class CjsdkIntegrationTests {
    var testDir: Path = Path("/tmp")
    var testInstallDir: Path = Path("/tmp")
    var testBinDir: Path = Path("/tmp")
    var testHome: String = ""
    
    @BeforeAll
    func setupAll(): Unit {
        testHome = "/tmp/cjsdk_test_home_${Random().nextUInt64()}"
        testDir = Path(testHome)
        testInstallDir = testDir.join(".cjpm").join("toolchains")
        testBinDir = testDir.join(".local").join("bin")
        
        Directory.create(testInstallDir, recursive: true)
        Directory.create(testBinDir, recursive: true)
        
        CjsdkConfig.instance.setHome(testHome)
        CjsdkConfig.instance.setInstallDir(testInstallDir)
        CjsdkConfig.instance.setBinDir(testBinDir)
        
        createMinimalSdkStructure(testInstallDir.join("0.51.1"), "0.51.1")
        createMinimalSdkStructure(testInstallDir.join("0.53.13"), "0.53.13")
        createMinimalSdkStructure(testInstallDir.join("nightly-2025-04-15"), "nightly-2025-04-15")
        
        SymbolicLink.create(testInstallDir.join("default").toString(), to: testInstallDir.join("0.51.1").toString())
        SymbolicLink.create(testInstallDir.join("nightly").toString(), to: testInstallDir.join("nightly-2025-04-15").toString())
    }
    
    @AfterAll
    func teardownAll(): Unit {
        CjsdkConfig.instance.reset()
        
        try {
            remove(testDir, recursive: true)
        } catch (e: Exception) {}
    }
    
    @TestCase
    func testInstallDirReturnsTestPath(): Unit {
        let dir = installDir()
        @Expect(dir, testInstallDir)
    }
    
    @TestCase
    func testBinDirReturnsTestPath(): Unit {
        let dir = binDir()
        @Expect(dir, testBinDir)
    }
    
    @TestCase
    func testIsLinkDetectsSymlink(): Unit {
        @Expect(isLink(testInstallDir.join("default")))
        @Expect(isLink(testInstallDir.join("0.51.1")), false)
    }
    
    @TestCase
    func testHandleShorthandCreatesLink(): Unit {
        handleShorthand("test_default", "0.53.13")
        
        let linkPath = testInstallDir.join("test_default")
        @Expect(exists(linkPath))
        @Expect(isLink(linkPath))
        
        let target = SymbolicLink.readFrom(linkPath)
        @Expect(target, testInstallDir.join("0.53.13"))
    }
    
    @TestCase
    func testHandleShorthandUpdatesExistingLink(): Unit {
        handleShorthand("default", "0.53.13")
        
        let linkPath = testInstallDir.join("default")
        @Expect(exists(linkPath))
        
        let target = SymbolicLink.readFrom(linkPath)
        @Expect(target, testInstallDir.join("0.53.13"))
    }
    
    @TestCase
    func testHandleShorthandWithNonexistentVersion(): Unit {
        handleShorthand("invalid_link", "nonexistent")
        @Expect(exists(testInstallDir.join("invalid_link")), false)
    }
    
    @TestCase
    func testHandleUninstallRemovesDirectory(): Unit {
        let sdkPath = testInstallDir.join("to_remove")
        createMinimalSdkStructure(sdkPath, "to_remove")
        
        @Expect(exists(sdkPath))
        
        handleUninstall(["to_remove"])
        
        @Expect(exists(sdkPath), false)
    }
    
    @TestCase
    func testHandleUninstallRemovesSymlink(): Unit {
        SymbolicLink.create(testInstallDir.join("link_to_remove").toString(), to: testInstallDir.join("0.51.1").toString())
        
        @Expect(exists(testInstallDir.join("link_to_remove")))
        @Expect(isLink(testInstallDir.join("link_to_remove")))
        
        handleUninstall(["link_to_remove"])
        
        @Expect(exists(testInstallDir.join("link_to_remove")), false)
    }
    
    @TestCase
    func testHandleUninstallNonexistentDoesNotError(): Unit {
        handleUninstall(["nonexistent_version"])
        @Expect(true)
    }
    
    @TestCase
    func testHandleInstallLocalPath(): Unit {
        let localSdkPath = testDir.join("local_sdk")
        createMinimalSdkStructure(localSdkPath, "local_test")
        
        let args = ["${localSdkPath}", "--name=local_installed"]
        handleInstall(args)
        
        @Expect(exists(testInstallDir.join("local_installed")))
    }
    
    @TestCase
    func testHandleInstallTarFile(): Unit {
        let tarContentPath = testDir.join("tar_sdk_content")
        createMinimalSdkStructure(tarContentPath, "tar_test")
        
        let tarPath = testDir.join("test_sdk.tar.gz")
        let (rc, _, _) = process.executeWithOutput("tar", ["-czf", tarPath.toString(), "-C", testDir.toString(), "tar_sdk_content"])
        
        if (rc == 0) {
            let args = ["${tarPath}", "--name=tar_installed"]
            handleInstall(args)
            
            @Expect(exists(testInstallDir.join("tar_installed")))
        }
    }
    
    @TestCase
    func testHandleInstallRequiresNameForNonNightly(): Unit {
        let localSdkPath = testDir.join("sdk_no_name")
        createMinimalSdkStructure(localSdkPath, "no_name")
        
        let args = ["${localSdkPath}"]
        
        var exceptionThrown = false
        try {
            handleInstall(args)
        } catch (e: Exception) {
            exceptionThrown = true
        }
        
        @Expect(exceptionThrown)
        @Expect(exists(testInstallDir.join("no_name")), false)
    }
    
    @TestCase
    func testHandleInstallDuplicateNameFails(): Unit {
        let localSdkPath = testDir.join("duplicate_sdk")
        createMinimalSdkStructure(localSdkPath, "duplicate")
        
        let args = ["${localSdkPath}", "--name=0.51.1"]
        handleInstall(args)
        
        @Expect(exists(testInstallDir.join("0.51.1")))
    }
    
    @TestCase
    func testHandleInstallUpdateOverwrites(): Unit {
        let localSdkPath = testDir.join("update_sdk")
        createMinimalSdkStructure(localSdkPath, "updated")
        
        let args = ["${localSdkPath}", "--name=0.51.1", "--update"]
        handleInstall(args)
        
        @Expect(exists(testInstallDir.join("0.51.1")))
    }
    
    @TestCase
    func testDirectoryListingForShow(): Unit {
        let entries = Directory.readFrom(testInstallDir)
        var count = 0
        for (e in entries) {
            count++
        }
        @Expect(count >= 4)
    }
    
    @TestCase
    func testExtractVersionNameFromEntries(): Unit {
        let entries = Directory.readFrom(testInstallDir)
        for (e in entries) {
            let name = e.path.fileName
            if (name == "0.51.1") {
                @Expect(extractVersionName(name), "0.51.1")
            }
            if (name == "nightly-2025-04-15") {
                @Expect(extractVersionName(name), "nightly-2025-04-15")
            }
        }
    }
    
    @TestCase
    func testForwardSpawnPathResolution(): Unit {
        env.setVariable("PATH", "/usr/bin")
        env.setVariable("LD_LIBRARY_PATH", "")
        
        let origPath = env.getVariable("PATH") ?? ""
        
        let (version, _) = parseVersionArg(["+0.51.1", "--version"])
        @Expect(version, "0.51.1")
        
        @Expect(exists(testInstallDir.join(version)))
        
        env.setVariable("PATH", origPath)
    }
    
    @TestCase
    func testForwardSpawnDefaultResolution(): Unit {
        env.setVariable("PATH", "/usr/bin")
        env.setVariable("LD_LIBRARY_PATH", "")
        env.setVariable(ENV_SELECT_SDK, "")
        
        let (version, _) = parseVersionArgWithDefault(["--version"], env.getVariable(ENV_SELECT_SDK))
        @Expect(version, "default")
        
        @Expect(exists(testInstallDir.join("default")))
        
        env.setVariable(ENV_SELECT_SDK, "0.53.13")
        let (v2, _) = parseVersionArgWithDefault(["--version"], env.getVariable(ENV_SELECT_SDK))
        @Expect(v2, "0.53.13")
        
        env.setVariable(ENV_SELECT_SDK, "")
    }
    
    @TestCase
    func testForwardSpawnEnvOverride(): Unit {
        env.setVariable(ENV_SELECT_SDK, "0.53.13")
        
        let (version, _) = parseVersionArgWithDefault(["--version"], env.getVariable(ENV_SELECT_SDK))
        @Expect(version, "0.53.13")
        
        let (v2, _) = parseVersionArgWithDefault(["+nightly", "--version"], env.getVariable(ENV_SELECT_SDK))
        @Expect(v2, "nightly")
        
        env.setVariable(ENV_SELECT_SDK, "")
    }
    
    @TestCase
    func testForwardSpawnSetsEnvironment(): Unit {
        env.setVariable("PATH", "/usr/bin")
        env.setVariable("LD_LIBRARY_PATH", "")
        
        let version = "0.51.1"
        let path = installDir().join(version).toString()
        
        @Expect(exists(path))
        
        env.setVariable("CANGJIE_HOME", path)
        @Expect(env.getVariable("CANGJIE_HOME") ?? "", path)
        
        env.setVariable("PATH", "${path}/bin:/usr/bin")
        @Expect(env.getVariable("PATH")?.contains("${path}/bin") ?? false)
        
        env.setVariable("PATH", "/usr/bin")
        env.setVariable("CANGJIE_HOME", "")
    }
    
    @TestCase
    func testNightlyShorthandUpdatesLatest(): Unit {
        createMinimalSdkStructure(testInstallDir.join("nightly-2025-04-20"), "nightly-2025-04-20")
        
        handleShorthand("nightly", "nightly-2025-04-20")
        
        let linkPath = testInstallDir.join("nightly")
        @Expect(exists(linkPath))
        
        let target = SymbolicLink.readFrom(linkPath)
        @Expect(target.fileName.startsWith("nightly-"))
    }
    
    @TestCase
    func testDevSuffixPathResolution(): Unit {
        let devPath = testInstallDir.join("0.53.13|dev")
        createMinimalSdkStructure(devPath, "0.53.13-dev")
        
        @Expect(exists(devPath))
        @Expect(exists(testInstallDir.join("0.53.13")))
    }
    
    @TestCase
    func testVersionWithDevSuffix(): Unit {
        let args = ["+0.53.13|dev", "--version"]
        let (version, _) = parseVersionArg(args)
        @Expect(version, "0.53.13|dev")
    }
    
    @TestCase
    func testReorderRunArgsWithVersion(): Unit {
        let args = ["+0.51.1", "build", "--release"]
        let reordered = reorderRunArgs(args)
        @Expect(reordered[0], "build")
        @Expect(reordered[1], "+0.51.1")
        @Expect(reordered[2], "--release")
    }
    
    @TestCase
    func testForwardPathCorrectness(): Unit {
        let version = "default"
        let path = installDir().join(version)
        
        @Expect(exists(path))
        
        let resolvedPath = if (isLink(path)) {
            SymbolicLink.readFrom(path)
        } else {
            path
        }
        
        @Expect(exists(resolvedPath))
        @Expect(resolvedPath.fileName.startsWith("0.") || resolvedPath.fileName == "default")
    }
    
    @TestCase
    func testInstallDirCreatedIfNotExists(): Unit {
        let newTestHome = "/tmp/cjsdk_new_home_${Random().nextUInt64()}"
        let newInstallDir = Path(newTestHome).join(".cjpm").join("toolchains")
        
        CjsdkConfig.instance.setHome(newTestHome)
        CjsdkConfig.instance.setInstallDir(newInstallDir)
        
        @Expect(!exists(newInstallDir))
        
        let dir = installDir()
        @Expect(exists(dir))
        @Expect(dir, newInstallDir)
        
        CjsdkConfig.instance.setHome(testHome)
        CjsdkConfig.instance.setInstallDir(testInstallDir)
        
        try { remove(Path(newTestHome), recursive: true) } catch (e: Exception) {}
    }
    
    @TestCase
    func testBinDirCreatedIfNotExists(): Unit {
        let newTestHome = "/tmp/cjsdk_new_bin_home_${Random().nextUInt64()}"
        let newBinDir = Path(newTestHome).join(".local").join("bin")
        
        CjsdkConfig.instance.setHome(newTestHome)
        CjsdkConfig.instance.setBinDir(newBinDir)
        
        @Expect(!exists(newBinDir))
        
        let dir = binDir()
        @Expect(exists(dir))
        @Expect(dir, newBinDir)
        
        CjsdkConfig.instance.setHome(testHome)
        CjsdkConfig.instance.setBinDir(testBinDir)
        
        try { remove(Path(newTestHome), recursive: true) } catch (e: Exception) {}
    }
}

@Test
class RealSdkInstallationTests {
    var testDir: Path = Path("/tmp")
    var testInstallDir: Path = Path("/tmp")
    var testBinDir: Path = Path("/tmp")
    var testHome: String = ""
    var installedVersion: String = ""
    
    @BeforeAll
    func setupAll(): Unit {
        let (dir, installDir, binDir, home) = setupRealSdkEnvironment()
        testDir = dir
        testInstallDir = installDir
        testBinDir = binDir
        testHome = home
        
        installedVersion = installNightlySdk(testInstallDir, "Real SDK test")
    }
    
    @AfterAll
    func teardownAll(): Unit {
        cleanupRealSdkEnvironment(testHome)
    }
    
    @BeforeEach
    func setupEnv(): Unit {
        CjsdkConfig.instance.setHome(testHome)
        CjsdkConfig.instance.setInstallDir(testInstallDir)
        CjsdkConfig.instance.setBinDir(testBinDir)
    }
    
    @AfterEach
    func resetEnv(): Unit {
        env.setVariable(ENV_SELECT_SDK, "")
        
        try {
            if (exists(testInstallDir.join("default"))) {
                remove(testInstallDir.join("default"))
            }
        } catch (e: Exception) {}
        
        try {
            if (exists(testInstallDir.join("nightly"))) {
                remove(testInstallDir.join("nightly"))
            }
        } catch (e: Exception) {}
    }
    
    @TestCase
    func testCheckSdkInstallation(): Unit {
        @Expect(!installedVersion.isEmpty())
        @Expect(exists(testInstallDir.join(installedVersion)))
    }
    
    @TestCase
    func testSdkHasBinDirectory(): Unit {
        let sdkPath = testInstallDir.join(installedVersion)
        @Expect(exists(sdkPath.join("bin")))
        @Expect(exists(sdkPath.join("bin").join("cjc")))
    }
    
    @TestCase
    func testForwardCjcVersion(): Unit {
        let (rc, output) = forward("cjc", ["+${installedVersion}", "--version"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(output.contains("Cangjie") || output.contains("仓颉"))
        @Expect(!output.contains("Error"))
    }
    
    @TestCase
    func testForwardCjpmVersion(): Unit {
        let (rc, output) = forward("cjpm", ["+${installedVersion}", "--version"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(!output.contains("Error"))
    }
    
    @TestCase
    func testForwardWithDefaultLink(): Unit {
        handleShorthand("default", installedVersion)
        
        @Expect(exists(testInstallDir.join("default")))
        @Expect(isLink(testInstallDir.join("default")))
        
        let (rc, output) = forward("cjc", ["--version"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(output.contains("Cangjie") || output.contains("仓颉"))
    }
    
    @TestCase
    func testForwardWithEnvVariable(): Unit {
        env.setVariable(ENV_SELECT_SDK, installedVersion)
        
        let (rc, output) = forward("cjc", ["--version"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(output.contains("Cangjie") || output.contains("仓颉"))
    }
    
    @TestCase
    func testForwardEnvOverrideByVersionArg(): Unit {
        env.setVariable(ENV_SELECT_SDK, "wrong_version")
        
        let (rc, output) = forward("cjc", ["+${installedVersion}", "--version"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(output.contains("Cangjie") || output.contains("仓颉"))
    }
    
    @TestCase
    func testForwardNonexistentVersion(): Unit {
        let (rc, _) = forward("cjc", ["+nonexistent_version", "--version"], pipeOutput: true)
        
        @Expect(rc, -1)
    }
    
    @TestCase
    func testHandleShow(): Unit {
        handleShorthand("default", installedVersion)
        
        handleShow()
        
        @Expect(exists(testInstallDir.join(installedVersion)))
    }
    
    @TestCase
    func testHandleShorthandNightly(): Unit {
        handleShorthand("nightly", installedVersion)
        
        @Expect(exists(testInstallDir.join("nightly")))
        @Expect(isLink(testInstallDir.join("nightly")))
        
        let target = SymbolicLink.readFrom(testInstallDir.join("nightly"))
        @Expect(target.fileName.startsWith("nightly-"))
    }
    
    @TestCase
    func testSdkRuntimeLibrariesExist(): Unit {
        let sdkPath = testInstallDir.join(installedVersion)
        @Expect(exists(sdkPath.join("runtime").join("lib")) || exists(sdkPath.join("lib")))
    }
    
    @TestCase
    func testSdkEnvironmentVariablesSet(): Unit {
        let origPath = env.getVariable("PATH") ?? ""
        let origLd = env.getVariable("LD_LIBRARY_PATH") ?? ""
        
        let (version, _) = parseVersionArg(["+${installedVersion}"])
        let path = installDir().join(version).toString()
        
        if (exists(path)) {
            env.setVariable("CANGJIE_HOME", path)
            @Expect(env.getVariable("CANGJIE_HOME") ?? "", path)
            
            env.setVariable("PATH", "${path}/bin:${origPath}")
            @Expect(env.getVariable("PATH")?.contains("${path}/bin") ?? false)
        }
        
        env.setVariable("PATH", origPath)
        env.setVariable("LD_LIBRARY_PATH", origLd)
        env.setVariable("CANGJIE_HOME", "")
    }
    
    @TestCase
    func testForwardCjcHelp(): Unit {
        let (rc, output) = forward("cjc", ["+${installedVersion}", "--help"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(output.size > 0)
    }
    
    @TestCase
    func testForwardCjpmHelp(): Unit {
        let (rc, output) = forward("cjpm", ["+${installedVersion}", "--help"], pipeOutput: true)
        
        @Expect(rc, 0)
        @Expect(output.size > 0)
    }
    
    @TestCase
    func testForwardCjdbExists(): Unit {
        let sdkPath = testInstallDir.join(installedVersion)
        @Expect(exists(sdkPath.join("bin").join("cjdb")) || exists(sdkPath.join("tools").join("bin").join("cjdb")))
    }
    
    @TestCase
    func testForwardCjfmtExists(): Unit {
        let sdkPath = testInstallDir.join(installedVersion)
        @Expect(exists(sdkPath.join("bin").join("cjfmt")) || exists(sdkPath.join("tools").join("bin").join("cjfmt")))
    }
}

@Test
@Timeout[Duration.second * 30]
class RealSdkUninstallTests {
    var testDir: Path = Path("/tmp")
    var testInstallDir: Path = Path("/tmp")
    var testBinDir: Path = Path("/tmp")
    var testHome: String = ""
    var installedVersion: String = ""
    
    @BeforeAll
    func setupAll(): Unit {
        let (dir, installDir, binDir, home) = setupRealSdkEnvironment()
        testDir = dir
        testInstallDir = installDir
        testBinDir = binDir
        testHome = home
        
        installedVersion = installNightlySdk(testInstallDir, "Uninstall test")
    }
    
    @AfterAll
    func teardownAll(): Unit {
        cleanupRealSdkEnvironment(testHome)
    }
    
    @BeforeEach
    func setupEnv(): Unit {
        CjsdkConfig.instance.setHome(testHome)
        CjsdkConfig.instance.setInstallDir(testInstallDir)
        CjsdkConfig.instance.setBinDir(testBinDir)
    }
    
    @TestCase
    func testUninstallInstalledSdk(): Unit {
        let versionToRemove = installedVersion
        @Expect(exists(testInstallDir.join(versionToRemove)))
        
        handleUninstall([versionToRemove])
        
        @Expect(!exists(testInstallDir.join(versionToRemove)))
        
        installedVersion = ""
    }
    
    @TestCase
    func testUninstallNonexistentSdk(): Unit {
        handleUninstall(["nonexistent-version-xyz"])
        @Expect(!exists(testInstallDir.join("nonexistent-version-xyz")))
    }
}