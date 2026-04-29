/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */
package cjsdk

import std.core.*
import std.fs.*
import std.env

public class CjsdkConfig {
    private var installDirOverride: ?Path = None
    private var binDirOverride: ?Path = None
    private var homeOverride: ?String = None
    
    public static let instance = CjsdkConfig()
    
    public func setInstallDir(path: Path) {
        installDirOverride = Some(path)
    }
    
    public func setBinDir(path: Path) {
        binDirOverride = Some(path)
    }
    
    public func setHome(home: String) {
        homeOverride = Some(home)
    }
    
    public func reset() {
        installDirOverride = None
        binDirOverride = None
        homeOverride = None
    }
    
    public func getHome(): String {
        homeOverride ?? env.getVariable("HOME").getOrThrow()
    }
    
    public func getInstallDir(): Path {
        if (let Some(path) <- installDirOverride) {
            if (!exists(path)) {
                Directory.create(path, recursive: true)
            }
            path
        } else {
            let path = Path(getHome()).join(".cjpm").join("toolchains")
            if (!exists(path)) {
                Directory.create(path, recursive: true)
            }
            path
        }
    }
    
    public func getBinDir(): Path {
        if (let Some(path) <- binDirOverride) {
            if (!exists(path)) {
                Directory.create(path, recursive: true)
            }
            path
        } else {
            let path = Path(getHome()).join(".local").join("bin")
            if (!exists(path)) {
                Directory.create(path, recursive: true)
            }
            path
        }
    }
}

public func configInstallDir(): Path {
    CjsdkConfig.instance.getInstallDir()
}

public func configBinDir(): Path {
    CjsdkConfig.instance.getBinDir()
}