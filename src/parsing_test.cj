/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025-2025. All rights reserved.
 */

package cjsdk

import std.core.*
import std.unittest.testmacro.*
import std.unittest.*

@Test
class ParseVersionArgTests {
    @TestCase
    func testVersionArgExtractsVersion() {
        let args = ["+0.53.13", "--version", "--help"]
        let (version, remaining) = parseVersionArg(args)
        @Expect(version, "0.53.13")
        @Expect(remaining.size, 2)
        @Expect(remaining[0], "--version")
        @Expect(remaining[1], "--help")
    }

    @TestCase
    func testVersionArgWithDevSuffix() {
        let args = ["+0.53.13|dev", "build"]
        let (version, remaining) = parseVersionArg(args)
        @Expect(version, "0.53.13|dev")
        @Expect(remaining.size, 1)
        @Expect(remaining[0], "build")
    }

    @TestCase
    func testNoVersionArgReturnsDefault() {
        let args = ["build", "--release"]
        let (version, remaining) = parseVersionArg(args)
        @Expect(version, "default")
        @Expect(remaining.size, 2)
        @Expect(remaining, args)
    }

    @TestCase
    func testEmptyArgsReturnsDefault() {
        let args = Array<String>()
        let (version, remaining) = parseVersionArg(args)
        @Expect(version, "default")
        @Expect(remaining.size, 0)
    }

    @TestCase
    func testEnvDefaultUsedWhenNoVersionArg() {
        let args = ["build"]
        let (version, remaining) = parseVersionArgWithDefault(args, Some("0.51.1"))
        @Expect(version, "0.51.1")
        @Expect(remaining, args)
    }

    @TestCase
    func testVersionArgOverridesEnvDefault() {
        let args = ["+0.53.13", "build"]
        let (version, remaining) = parseVersionArgWithDefault(args, Some("0.51.1"))
        @Expect(version, "0.53.13")
        @Expect(remaining.size, 1)
    }

    @TestCase
    func testEmptyEnvDefaultFallsBackToDefault() {
        let args = ["build"]
        let (version, _) = parseVersionArgWithDefault(args, Some(""))
        @Expect(version, "default")
    }

    @TestCase
    func testNoneEnvDefaultFallsBackToDefault() {
        let args = ["build"]
        let (version, _) = parseVersionArgWithDefault(args, None)
        @Expect(version, "default")
    }
}

@Test
class ParseNightlyDateTests {
    @TestCase
    func testValidNightlyDate() {
        let result = parseNightlyDate("nightly-2025-04-15")
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "20250415")
    }

    @TestCase
    func testValidNightlyDateDifferentYear() {
        let result = parseNightlyDate("nightly-2024-12-31")
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "20241231")
    }

    @TestCase
    func testInvalidNightlyDateWrongFormat() {
        let result = parseNightlyDate("nightly-2025-4-15")
        @Expect(result.isNone())
    }

    @TestCase
    func testInvalidNightlyDateNoHyphens() {
        let result = parseNightlyDate("nightly-20250415")
        @Expect(result.isNone())
    }

    @TestCase
    func testInvalidNotNightly() {
        let result = parseNightlyDate("0.53.13")
        @Expect(result.isNone())
    }

    @TestCase
    func testInvalidEmptyString() {
        let result = parseNightlyDate("")
        @Expect(result.isNone())
    }

    @TestCase
    func testNightlyOnlyNoDate() {
        let result = parseNightlyDate("nightly")
        @Expect(result.isNone())
    }

    @TestCase
    func testNightlyWithDevSuffix() {
        let result = parseNightlyDate("nightly-2025-04-15|dev")
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "20250415")
    }
}

@Test
class ExtractVersionNameTests {
    @TestCase
    func testExtractFromPlainName() {
        let result = extractVersionName("0.53.13")
        @Expect(result, "0.53.13")
    }

    @TestCase
    func testExtractFromDevSuffix() {
        let result = extractVersionName("0.53.13|dev")
        @Expect(result, "0.53.13")
    }

    @TestCase
    func testExtractFromNightlyDev() {
        let result = extractVersionName("nightly-2025-04-15|dev")
        @Expect(result, "nightly-2025-04-15")
    }

    @TestCase
    func testExtractFromDefault() {
        let result = extractVersionName("default")
        @Expect(result, "default")
    }

    @TestCase
    func testExtractFromMultipleSuffixes() {
        let result = extractVersionName("0.53.13|dev|extra")
        @Expect(result, "0.53.13")
    }

    @TestCase
    func testExtractFromEmptyString() {
        let result = extractVersionName("")
        @Expect(result, "")
    }
}

@Test
class MatchSdkAssetNameTests {
    @TestCase
    func testMatchValidSdkAsset() {
        let assetName = "cangjie-sdk-linux-x64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchSdkAssetName(assetName, "linux", "x64", "20250415"))
    }

    @TestCase
    func testMatchSdkAssetWithDot1Suffix() {
        let assetName = "cangjie-sdk-linux-x64-1.0.53.13-202504151234.1.tar.gz"
        @Expect(matchSdkAssetName(assetName, "linux", "x64", "20250415"))
    }

    @TestCase
    func testMatchSdkAssetDifferentArch() {
        let assetName = "cangjie-sdk-linux-arm64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchSdkAssetName(assetName, "linux", "arm64", "20250415"))
    }

    @TestCase
    func testNoMatchWrongOs() {
        let assetName = "cangjie-sdk-windows-x64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchSdkAssetName(assetName, "linux", "x64", "20250415"), false)
    }

    @TestCase
    func testNoMatchWrongArch() {
        let assetName = "cangjie-sdk-linux-x64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchSdkAssetName(assetName, "linux", "arm64", "20250415"), false)
    }

    @TestCase
    func testNoMatchWrongDate() {
        let assetName = "cangjie-sdk-linux-x64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchSdkAssetName(assetName, "linux", "x64", "20250416"), false)
    }

    @TestCase
    func testNoMatchZipInsteadOfTarGz() {
        let assetName = "cangjie-sdk-linux-x64-1.0.53.13-202504151234.zip"
        @Expect(matchSdkAssetName(assetName, "linux", "x64", "20250415"), false)
    }

    @TestCase
    func testNoMatchStdxAsset() {
        let assetName = "cangjie-stdx-linux-x64-1.0.53.13-202504151234.zip"
        @Expect(matchSdkAssetName(assetName, "linux", "x64", "20250415"), false)
    }
}

@Test
class MatchStdxAssetNameTests {
    @TestCase
    func testMatchValidStdxAsset() {
        let assetName = "cangjie-stdx-linux-x64-1.0.53.13-202504151234.zip"
        @Expect(matchStdxAssetName(assetName, "linux", "x64", "20250415"))
    }

    @TestCase
    func testMatchStdxAssetWithDot1Suffix() {
        let assetName = "cangjie-stdx-linux-x64-1.0.53.13-202504151234.1.zip"
        @Expect(matchStdxAssetName(assetName, "linux", "x64", "20250415"))
    }

    @TestCase
    func testNoMatchWrongExtension() {
        let assetName = "cangjie-stdx-linux-x64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchStdxAssetName(assetName, "linux", "x64", "20250415"), false)
    }

    @TestCase
    func testNoMatchSdkAsset() {
        let assetName = "cangjie-sdk-linux-x64-1.0.53.13-202504151234.tar.gz"
        @Expect(matchStdxAssetName(assetName, "linux", "x64", "20250415"), false)
    }
}

@Test
class GenerateNightlyNameFromUrlTests {
    @TestCase
    func testGenerateFromValidUrl() {
        let url = "https://example.com/cangjie-sdk-linux-x64-1.0.53.13-alpha.202504151234.tar.gz"
        let result = generateNightlyNameFromUrl(url)
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "nightly-2025-04-15")
    }

    @TestCase
    func testGenerateFromUrlWithDot1() {
        let url = "https://example.com/cangjie-sdk-linux-x64-1.0.53.13-alpha.202504151234.1.tar.gz"
        let result = generateNightlyNameFromUrl(url)
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "nightly-2025-04-15")
    }

    @TestCase
    func testGenerateFromUrlDifferentYear() {
        let url = "https://example.com/cangjie-sdk-linux-x64-1.0.53.13-alpha.202412311234.tar.gz"
        let result = generateNightlyNameFromUrl(url)
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "nightly-2024-12-31")
    }

    @TestCase
    func testNoYearInUrl() {
        let url = "https://example.com/cangjie-sdk-linux-x64-1.0.53.13.tar.gz"
        let result = generateNightlyNameFromUrl(url)
        @Expect(result.isNone())
    }

    @TestCase
    func testEmptyUrl() {
        let result = generateNightlyNameFromUrl("")
        @Expect(result.isNone())
    }

    @TestCase
    func testUrlWithStdxAsset() {
        let url = "https://example.com/cangjie-stdx-linux-x64-1.0.53.13-alpha.202504151234.zip"
        let result = generateNightlyNameFromUrl(url)
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "nightly-2025-04-15")
    }

    @TestCase
    func testUrlWithGitcodePattern() {
        let url = "https://gitcode.com/Cangjie/nightly_build/releases/download/1.1.0-alpha.20260427010057/cangjie-sdk-linux-x64-1.1.0-alpha.20260427010057.tar.gz"
        let result = generateNightlyNameFromUrl(url)
        @Expect(result.isSome())
        @Expect(result.getOrThrow(), "nightly-2026-04-27")
    }
}

@Test
class ReorderRunArgsTests {
    @TestCase
    func testReorderVersionFirst() {
        let args = ["+0.51.1", "build", "--release"]
        let reordered = reorderRunArgs(args)
        @Expect(reordered[0], "build")
        @Expect(reordered[1], "+0.51.1")
        @Expect(reordered[2], "--release")
    }

    @TestCase
    func testNoReorderWhenCommandFirst() {
        let args = ["cjc", "--version"]
        let reordered = reorderRunArgs(args)
        @Expect(reordered, args)
    }

    @TestCase
    func testNoReorderWithoutPlusPrefix() {
        let args = ["0.53.13", "cjc", "--version"]
        let reordered = reorderRunArgs(args)
        @Expect(reordered, args)
    }

    @TestCase
    func testReorderWithTwoArgs() {
        let args = ["+nightly", "build"]
        let reordered = reorderRunArgs(args)
        @Expect(reordered.size, 2)
        @Expect(reordered[0], "build")
        @Expect(reordered[1], "+nightly")
    }

    @TestCase
    func testNoReorderSingleArg() {
        let args = ["+0.53.13"]
        let reordered = reorderRunArgs(args)
        @Expect(reordered, args)
    }

    @TestCase
    func testNoReorderEmptyArgs() {
        let args = Array<String>()
        let reordered = reorderRunArgs(args)
        @Expect(reordered.size, 0)
    }
}

@Test
class IsValidNightlyNameTests {
    @TestCase
    func testValidNightlyName() {
        @Expect(isValidNightlyName("nightly-2025-04-15"))
    }

    @TestCase
    func testValidNightlyNameWithDev() {
        @Expect(isValidNightlyName("nightly-2025-04-15|dev"))
    }

    @TestCase
    func testInvalidNightlyName() {
        @Expect(isValidNightlyName("0.53.13"), false)
    }

    @TestCase
    func testInvalidNightlyOnly() {
        @Expect(isValidNightlyName("nightly"), false)
    }

    @TestCase
    func testInvalidWrongFormat() {
        @Expect(isValidNightlyName("nightly-2025-4-15"), false)
    }
}

@Test
class OptionOrExtensionTests {
    @TestCase
    func testOrSomeSome() {
        let a = Some(1)
        let b = Some(2)
        @Expect(a.or(b), Some(1))
    }

    @TestCase
    func testOrSomeNone() {
        let a = Some(1)
        let b = None<Int64>
        @Expect(a.or(b), Some(1))
    }

    @TestCase
    func testOrNoneSome() {
        let a = None<Int64>
        let b = Some(2)
        @Expect(a.or(b), Some(2))
    }

    @TestCase
    func testOrNoneNone() {
        let a = None<Int64>
        let b = None<Int64>
        @Expect(a.or(b), None<Int64>)
    }

    @TestCase
    func testOrChaining() {
        let a = None<Int64>
        let b = None<Int64>
        let c = Some(3)
        @Expect(a.or(b).or(c), Some(3))
    }
}
