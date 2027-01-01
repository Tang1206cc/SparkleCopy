"""Build a signed universal application in a new output directory."""
from pathlib import Path
import argparse
import os
import plistlib
import re
import stat
import subprocess

ROOT = Path(__file__).resolve().parents[1]
def run(*args):
    subprocess.run(args, check=True, cwd=ROOT)

def output(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()

def identity(release):
    kind = 'Developer ID Application' if release else 'Apple Development'
    identities = output('security', 'find-identity', '-v', '-p', 'codesigning')
    matches = re.findall(r'([A-F0-9]{40}) "' + kind + r': [^"]+"', identities)
    selected = os.environ.get('SPARKLECOPY_SIGN_IDENTITY')
    if selected in matches:
        return selected
    if selected or len(matches) != 1:
        raise SystemExit(f'Select a valid {kind} SHA-1 with SPARKLECOPY_SIGN_IDENTITY.')
    return matches[0]

def sign(app, signer, release):
    meta = app/'Contents/Info.plist'
    if release:
        run('plutil', '-insert', 'SparkleCopyDistribution', '-string', 'github', meta)
    framework = app/'Contents/Frameworks/Sparkle.framework'
    base = framework/'Versions/B'
    options = ['codesign', '--force', '--sign', signer, '--options', 'runtime',
               '--timestamp' if release else '--timestamp=none']
    for child in ['XPCServices/Installer.xpc', 'XPCServices/Downloader.xpc', 'Autoupdate', 'Updater.app']:
        run(*options, base/child)
    run(*options, framework)
    run(*options, '--entitlements', 'Resources/SparkleCopy.entitlements', app)
    verify(app, release)

def verify_release_bundle(app, info):
    expected = plistlib.loads((ROOT/'Resources/Info.plist').read_bytes())
    for key in ('CFBundleShortVersionString', 'CFBundleVersion', 'LSMinimumSystemVersion',
                'SUFeedURL', 'SUPublicEDKey', 'SURequireSignedFeed',
                'SURequireFeedBundleIdentifier', 'SUVerifyUpdateBeforeExtraction'):
        if info.get(key) != expected[key]:
            raise SystemExit(f'Release metadata mismatch: {key}')
    if info.get('CFBundleIdentifier') != 'com.sparklecopy.mac':
        raise SystemExit('Release bundle identifier mismatch')
    # Code signing alone does not catch owner-only files created under umask 077.
    for path in [app, *app.rglob('*')]:
        if path.is_symlink():
            if app.resolve() not in path.resolve(strict=True).parents:
                raise SystemExit(f'Link outside app: {path}')
            continue
        mode = stat.S_IMODE(path.stat().st_mode)
        wanted = 0o755 if path.is_dir() or mode & 0o111 else 0o644
        if mode != wanted:
            raise SystemExit(f'Unexpected permissions {mode:o} on {path}. Rebuild with umask 022.')
    if not os.access(app/'Contents/MacOS/SparkleCopy', os.X_OK):
        raise SystemExit('Missing or non-executable application binary')

def verify(app, release):
    run('codesign', '--verify', '--deep', '--strict', app)
    resources = app/'Contents/Resources'
    for name in ['LICENSE', 'NOTICE', 'Distribution.json', 'Sparkle-LICENSE']:
        run('cmp', ROOT/'Sources/SparkleCopy/DistributionResources'/name, resources/name)
    for name in ['LICENSE', 'NOTICE']:
        run('cmp', ROOT/name, resources/name)
    info = plistlib.loads((app/'Contents/Info.plist').read_bytes())
    if (info.get('SparkleCopyDistribution') == 'github') != release:
        raise SystemExit('Distribution mode mismatch')
    if release:
        verify_release_bundle(app, info)
    for item in (app/'Contents').rglob('*'):
        if not item.is_file() or item.is_symlink() or not os.access(item, os.X_OK):
            continue
        if 'Mach-O' not in output('file', '-b', item):
            continue
        if set(output('lipo','-archs',item).split()) != {'arm64','x86_64'}:
            raise SystemExit(f'Invalid architecture for {item.name}')
        if release:
            detail = subprocess.check_output(['codesign', '-dv', '--verbose=4', item],
                                               stderr=subprocess.STDOUT, text=True)
            if not all(key in detail for key in ['Authority=Developer ID Application:', 'Timestamp=', 'runtime']):
                raise SystemExit(f'Invalid signature for {item.name}')
    actual = plistlib.loads(subprocess.check_output(['codesign','-d','--entitlements','-', '--xml',app],
                                                    stderr=subprocess.DEVNULL))
    if actual != plistlib.loads((ROOT/'Resources/SparkleCopy.entitlements').read_bytes()):
        raise SystemExit('Unexpected entitlements')
    print('Verified', app)

def build(dest, release):
    if release and output('git', 'status', '--porcelain'):
        raise SystemExit('Release requires a clean checkout.')
    signer = identity(release)
    dest.mkdir(parents=True, exist_ok=False)
    run('bash', 'scripts/prepare-framework.sh')
    run('xcodebuild', '-project', 'SparkleCopy.xcodeproj', '-scheme', 'SparkleCopy',
        '-configuration', 'Release', '-destination', 'generic/platform=macOS',
        '-derivedDataPath', dest/'Build', 'ARCHS=arm64 x86_64', 'ONLY_ACTIVE_ARCH=NO',
        'CODE_SIGNING_ALLOWED=NO', 'build')
    app = dest/'SparkleCopy.app'
    run('ditto', '--noextattr', '--norsrc', dest/'Build/Build/Products/Release/SparkleCopy.app', app)
    sign(app, signer, release)
    if release:
        (dest/'commit').write_text(output('git','rev-parse','HEAD')+'\n')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dest', type=Path)
    parser.add_argument('--release', action='store_true')
    args = parser.parse_args()
    build(args.dest.resolve(), args.release)
