from pathlib import Path
import hashlib
root = Path(__file__).resolve().parent.parent
project = root / 'SparkleCopy.xcodeproj'
project.mkdir(exist_ok=True)
def uid(s): return hashlib.sha1(s.encode()).hexdigest()[:24].upper()
def q(s): return '"' + s.replace('"', '\\"') + '"'
objects=[]
def add(key, body): objects.append(f'{uid(key)} = {{ {body} }};')
sources=sorted(str(p.relative_to(root)) for p in (root/'Sources').rglob('*.swift'))
resources=['Resources/AppIcon.icns','Resources/PrivacyInfo.xcprivacy']
resources += sorted(str(p.relative_to(root)) for p in (root/'Sources/SparkleCopy/DistributionResources').iterdir() if p.is_file() and not p.name.startswith('.'))
refs=[uid('sparkle')]
add('sparkle','isa = PBXFileReference; lastKnownFileType = wrapper.xcframework; path = output/SparkleSDK/Sparkle.xcframework; sourceTree = SOURCE_ROOT;')
add('link',f'isa = PBXBuildFile; fileRef = {uid("sparkle")};')
add('copy',f'isa = PBXBuildFile; fileRef = {uid("sparkle")}; settings = {{ATTRIBUTES = (CodeSignOnCopy,RemoveHeadersOnCopy,);}};')
add('embed',f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 10; files = ({uid("copy")}); name = "Embed Frameworks"; runOnlyForDeploymentPostprocessing = 0;')
for path in sources+resources:
 typ='sourcecode.swift' if path.endswith('.swift') else 'image.icns' if path.endswith('.icns') else 'text.json' if path.endswith('.json') else 'image.png' if path.endswith('.png') else 'text.xml' if path.endswith('.xcprivacy') else 'text'
 add('file:'+path, f'isa = PBXFileReference; lastKnownFileType = {typ}; path = {q(path)}; sourceTree = SOURCE_ROOT;')
 add('build:'+path, f'isa = PBXBuildFile; fileRef = {uid("file:"+path)};')
 refs.append(uid('file:'+path))
add('app', 'isa = PBXFileReference; explicitFileType = wrapper.application; path = SparkleCopy.app; sourceTree = BUILT_PRODUCTS_DIR;')
add('products', f'isa = PBXGroup; children = ({uid("app")}); name = Products; sourceTree = "<group>";')
add('main', f'isa = PBXGroup; children = ({",".join(refs+[uid("products")])}); sourceTree = "<group>";')
for name, paths, isa in [('sources',sources,'PBXSourcesBuildPhase'),('resources',resources,'PBXResourcesBuildPhase')]:
 add(name, f'isa = {isa}; buildActionMask = 2147483647; files = ({",".join(uid("build:"+p) for p in paths)}); runOnlyForDeploymentPostprocessing = 0;')
add('frameworks',f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({uid("link")}); runOnlyForDeploymentPostprocessing = 0;')
settings='MACOSX_DEPLOYMENT_TARGET = 15.0; SDKROOT = macosx; SWIFT_VERSION = 5.0; CLANG_ENABLE_MODULES = YES;'
appsettings='LD_RUNPATH_SEARCH_PATHS = "@executable_path/../Frameworks"; PRODUCT_NAME = SparkleCopy; PRODUCT_BUNDLE_IDENTIFIER = com.sparklecopy.mac; INFOPLIST_FILE = Resources/Info.plist; CODE_SIGN_ENTITLEMENTS = Resources/SparkleCopy.entitlements; ENABLE_APP_SANDBOX = YES; ENABLE_HARDENED_RUNTIME = YES; GENERATE_INFOPLIST_FILE = NO; CODE_SIGN_STYLE = Manual; COMBINE_HIDPI_IMAGES = YES; SWIFT_EMIT_LOC_STRINGS = NO;'
for scope in ['project','target']:
 for config in ['Debug','Release']:
  flags=settings if scope=='project' else appsettings
  if config=='Debug': flags+=' SWIFT_OPTIMIZATION_LEVEL = "-Onone"; DEBUG_INFORMATION_FORMAT = dwarf;'
  else: flags+=' SWIFT_OPTIMIZATION_LEVEL = "-O"; DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";'
  add(scope+config, f'isa = XCBuildConfiguration; buildSettings = {{{flags}}}; name = {config};')
 add(scope+'configs',f'isa = XCConfigurationList; buildConfigurations = ({uid(scope+"Debug")},{uid(scope+"Release")}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
add('target',f'isa = PBXNativeTarget; buildConfigurationList = {uid("targetconfigs")}; buildPhases = ({uid("sources")},{uid("frameworks")},{uid("resources")},{uid("embed")}); buildRules = (); dependencies = (); name = SparkleCopy; productName = SparkleCopy; productReference = {uid("app")}; productType = "com.apple.product-type.application";')
add('project',f'isa = PBXProject; attributes = {{LastUpgradeCheck = 2700; }}; buildConfigurationList = {uid("projectconfigs")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = "zh-Hans"; hasScannedForEncodings = 0; knownRegions = ("zh-Hans", "zh-Hant", en, ja, de, fr, es, ko, "pt-BR", it, nl, ru, Base); mainGroup = {uid("main")}; productRefGroup = {uid("products")}; projectDirPath = ""; projectRoot = ""; targets = ({uid("target")});')
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(objects)+f'\n}}; rootObject = {uid("project")}; }}\n')
schemes=project/'xcshareddata/xcschemes'; schemes.mkdir(parents=True,exist_ok=True)
ref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target")}" BuildableName="SparkleCopy.app" BlueprintName="SparkleCopy" ReferencedContainer="container:SparkleCopy.xcodeproj"/>'
(schemes/'SparkleCopy.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref}</BuildActionEntry></BuildActionEntries></BuildAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print('Generated SparkleCopy.xcodeproj')
