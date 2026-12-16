#!/usr/bin/env python3
"""Generates a clean Mac App Store Xcode project (SpiderMac.xcodeproj) with App Sandbox,
PrivacyInfo.xcprivacy, AppIcon.appiconset, and a shared scheme wired to SpiderMac.storekit."""

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJ_DIR = ROOT / "SpiderMac.xcodeproj"
SCHEME_DIR = PROJ_DIR / "xcshareddata" / "xcschemes"

def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()

core_files = sorted((ROOT / "Sources" / "SpiderCore").glob("*.swift"))
app_files = sorted((ROOT / "Sources" / "SpiderMacApp").glob("*.swift"))

# Fixed stable IDs
ROOT_OBJ = uid("root")
MAIN_GRP = uid("main-group")
SRC_GRP = uid("sources-group")
CORE_GRP = uid("core-group")
APP_GRP = uid("app-group")
MAS_GRP = uid("mas-group")
PROD_GRP = uid("products-group")

CORE_TARGET = uid("target-SpiderCore")
APP_TARGET = uid("target-SpiderMac")
CORE_PROD = uid("prod-libSpiderCore.a")
APP_PROD = uid("prod-SpiderMac.app")

CORE_SRC_PHASE = uid("phase-core-sources")
APP_SRC_PHASE = uid("phase-app-sources")
APP_FW_PHASE = uid("phase-app-frameworks")
APP_RES_PHASE = uid("phase-app-resources")

CORE_DEP = uid("dep-core")
CORE_PROXY = uid("proxy-core")
CORE_LINK_BF = uid("bf-link-core")

PROJ_CFG_LIST = uid("cfglist-proj")
PROJ_DBG = uid("cfg-proj-debug")
PROJ_REL = uid("cfg-proj-release")

CORE_CFG_LIST = uid("cfglist-core")
CORE_DBG = uid("cfg-core-debug")
CORE_REL = uid("cfg-core-release")

APP_CFG_LIST = uid("cfglist-app")
APP_DBG = uid("cfg-app-debug")
APP_REL = uid("cfg-app-release")

# MAS resource file refs
INFO_PLIST_REF = uid("ref-Info.plist")
ENTITLEMENTS_REF = uid("ref-SpiderMac.entitlements")
PRIVACY_REF = uid("ref-PrivacyInfo.xcprivacy")
PRIVACY_BF = uid("bf-PrivacyInfo.xcprivacy")
ASSETS_REF = uid("ref-Assets.xcassets")
ASSETS_BF = uid("bf-Assets.xcassets")
STOREKIT_REF = uid("ref-SpiderMac.storekit")

build_files = []
file_refs = []
core_src_bfs = []
core_grp_refs = []
app_src_bfs = []
app_grp_refs = []

for f in core_files:
    rel = f.relative_to(ROOT).as_posix()
    ref_id = uid(f"ref-{rel}")
    bf_id = uid(f"bf-{rel}")
    file_refs.append(f'\t\t{ref_id} /* {f.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = "{f.name}"; path = "{rel}"; sourceTree = "<group>"; }};')
    build_files.append(f'\t\t{bf_id} /* {f.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {f.name} */; }};')
    core_src_bfs.append(f'\t\t\t\t{bf_id} /* {f.name} in Sources */,')
    core_grp_refs.append(f'\t\t\t\t{ref_id} /* {f.name} */,')

for f in app_files:
    rel = f.relative_to(ROOT).as_posix()
    ref_id = uid(f"ref-{rel}")
    bf_id = uid(f"bf-{rel}")
    file_refs.append(f'\t\t{ref_id} /* {f.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = "{f.name}"; path = "{rel}"; sourceTree = "<group>"; }};')
    build_files.append(f'\t\t{bf_id} /* {f.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {f.name} */; }};')
    app_src_bfs.append(f'\t\t\t\t{bf_id} /* {f.name} in Sources */,')
    app_grp_refs.append(f'\t\t\t\t{ref_id} /* {f.name} */,')

# Static product + MAS file refs
file_refs.extend([
    f'\t\t{CORE_PROD} /* libSpiderCore.a */ = {{isa = PBXFileReference; explicitFileType = archive.ar; includeInIndex = 0; path = libSpiderCore.a; sourceTree = BUILT_PRODUCTS_DIR; }};',
    f'\t\t{APP_PROD} /* SpiderMac.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = SpiderMac.app; sourceTree = BUILT_PRODUCTS_DIR; }};',
    f'\t\t{INFO_PLIST_REF} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = Info.plist; path = MacAppStore/Info.plist; sourceTree = "<group>"; }};',
    f'\t\t{ENTITLEMENTS_REF} /* SpiderMac.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; name = SpiderMac.entitlements; path = MacAppStore/SpiderMac.entitlements; sourceTree = "<group>"; }};',
    f'\t\t{PRIVACY_REF} /* PrivacyInfo.xcprivacy */ = {{isa = PBXFileReference; lastKnownFileType = text.xml; name = PrivacyInfo.xcprivacy; path = MacAppStore/PrivacyInfo.xcprivacy; sourceTree = "<group>"; }};',
    f'\t\t{ASSETS_REF} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = Assets.xcassets; path = MacAppStore/Assets.xcassets; sourceTree = "<group>"; }};',
    f'\t\t{STOREKIT_REF} /* SpiderMac.storekit */ = {{isa = PBXFileReference; lastKnownFileType = text; name = SpiderMac.storekit; path = MacAppStore/SpiderMac.storekit; sourceTree = "<group>"; }};',
])

build_files.extend([
    f'\t\t{CORE_LINK_BF} /* libSpiderCore.a in Frameworks */ = {{isa = PBXBuildFile; fileRef = {CORE_PROD} /* libSpiderCore.a */; }};',
    f'\t\t{PRIVACY_BF} /* PrivacyInfo.xcprivacy in Resources */ = {{isa = PBXBuildFile; fileRef = {PRIVACY_REF} /* PrivacyInfo.xcprivacy */; }};',
    f'\t\t{ASSETS_BF} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ASSETS_REF} /* Assets.xcassets */; }};',
])

pbxproj = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{CORE_PROXY} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {ROOT_OBJ} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {CORE_TARGET};
			remoteInfo = SpiderCore;
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{APP_FW_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{CORE_LINK_BF} /* libSpiderCore.a in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{MAIN_GRP} = {{
			isa = PBXGroup;
			children = (
				{SRC_GRP} /* Sources */,
				{MAS_GRP} /* MacAppStore */,
				{PROD_GRP} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{SRC_GRP} /* Sources */ = {{
			isa = PBXGroup;
			children = (
				{CORE_GRP} /* SpiderCore */,
				{APP_GRP} /* SpiderMacApp */,
			);
			name = Sources;
			sourceTree = "<group>";
		}};
		{CORE_GRP} /* SpiderCore */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(core_grp_refs)}
			);
			name = SpiderCore;
			sourceTree = "<group>";
		}};
		{APP_GRP} /* SpiderMacApp */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(app_grp_refs)}
			);
			name = SpiderMacApp;
			sourceTree = "<group>";
		}};
		{MAS_GRP} /* MacAppStore */ = {{
			isa = PBXGroup;
			children = (
				{INFO_PLIST_REF} /* Info.plist */,
				{ENTITLEMENTS_REF} /* SpiderMac.entitlements */,
				{PRIVACY_REF} /* PrivacyInfo.xcprivacy */,
				{ASSETS_REF} /* Assets.xcassets */,
				{STOREKIT_REF} /* SpiderMac.storekit */,
			);
			name = MacAppStore;
			sourceTree = "<group>";
		}};
		{PROD_GRP} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{CORE_PROD} /* libSpiderCore.a */,
				{APP_PROD} /* SpiderMac.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{CORE_TARGET} /* SpiderCore */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {CORE_CFG_LIST} /* Build configuration list for PBXNativeTarget "SpiderCore" */;
			buildPhases = (
				{CORE_SRC_PHASE} /* Sources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = SpiderCore;
			productName = SpiderCore;
			productReference = {CORE_PROD} /* libSpiderCore.a */;
			productType = "com.apple.product-type.library.static";
		}};
		{APP_TARGET} /* SpiderMac */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {APP_CFG_LIST} /* Build configuration list for PBXNativeTarget "SpiderMac" */;
			buildPhases = (
				{APP_SRC_PHASE} /* Sources */,
				{APP_FW_PHASE} /* Frameworks */,
				{APP_RES_PHASE} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{CORE_DEP} /* PBXTargetDependency */,
			);
			name = SpiderMac;
			productName = SpiderMac;
			productReference = {APP_PROD} /* SpiderMac.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{ROOT_OBJ} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
			}};
			buildConfigurationList = {PROJ_CFG_LIST} /* Build configuration list for PBXProject "SpiderMac" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {MAIN_GRP};
			productRefGroup = {PROD_GRP} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{CORE_TARGET} /* SpiderCore */,
				{APP_TARGET} /* SpiderMac */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{APP_RES_PHASE} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{ASSETS_BF} /* Assets.xcassets in Resources */,
				{PRIVACY_BF} /* PrivacyInfo.xcprivacy in Resources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{CORE_SRC_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(core_src_bfs)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{APP_SRC_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(app_src_bfs)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{CORE_DEP} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {CORE_TARGET} /* SpiderCore */;
			targetProxy = {CORE_PROXY} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		{PROJ_DBG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = macosx;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 6.0;
			}};
			name = Debug;
		}};
		{PROJ_REL} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				SDKROOT = macosx;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_VERSION = 6.0;
			}};
			name = Release;
		}};
		{CORE_DBG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
			}};
			name = Debug;
		}};
		{CORE_REL} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
			}};
			name = Release;
		}};
		{APP_DBG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = MacAppStore/SpiderMac.entitlements;
				CODE_SIGN_STYLE = Automatic;
				COMBINE_HIDPI_IMAGES = YES;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_HARDENED_RUNTIME = YES;
				INFOPLIST_FILE = MacAppStore/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MARKETING_VERSION = 1.3.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.spidermac.app;
				PRODUCT_NAME = SpiderMac;
			}};
			name = Debug;
		}};
		{APP_REL} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = MacAppStore/SpiderMac.entitlements;
				CODE_SIGN_STYLE = Automatic;
				COMBINE_HIDPI_IMAGES = YES;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_HARDENED_RUNTIME = YES;
				INFOPLIST_FILE = MacAppStore/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MARKETING_VERSION = 1.3.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.spidermac.app;
				PRODUCT_NAME = SpiderMac;
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{PROJ_CFG_LIST} /* Build configuration list for PBXProject "SpiderMac" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{PROJ_DBG} /* Debug */,
				{PROJ_REL} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{CORE_CFG_LIST} /* Build configuration list for PBXNativeTarget "SpiderCore" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{CORE_DBG} /* Debug */,
				{CORE_REL} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{APP_CFG_LIST} /* Build configuration list for PBXNativeTarget "SpiderMac" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{APP_DBG} /* Debug */,
				{APP_REL} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {ROOT_OBJ} /* Project object */;
}}
"""

xcscheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{APP_TARGET}"
               BuildableName = "SpiderMac.app"
               BlueprintName = "SpiderMac"
               ReferencedContainer = "container:SpiderMac.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{APP_TARGET}"
            BuildableName = "SpiderMac.app"
            BlueprintName = "SpiderMac"
            ReferencedContainer = "container:SpiderMac.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
      <StoreKitConfigurationFileReference
         identifier = "../../../MacAppStore/SpiderMac.storekit">
      </StoreKitConfigurationFileReference>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{APP_TARGET}"
            BuildableName = "SpiderMac.app"
            BlueprintName = "SpiderMac"
            ReferencedContainer = "container:SpiderMac.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""

PROJ_DIR.mkdir(parents=True, exist_ok=True)
SCHEME_DIR.mkdir(parents=True, exist_ok=True)
(PROJ_DIR / "project.pbxproj").write_text(pbxproj, encoding="utf-8")
(SCHEME_DIR / "SpiderMac.xcscheme").write_text(xcscheme, encoding="utf-8")
print(f"Generated {PROJ_DIR} ({len(core_files)} SpiderCore files, {len(app_files)} SpiderMacApp files)")
