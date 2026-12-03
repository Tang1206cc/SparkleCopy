"""Local package checks; --for-submission fails closed on local release blockers.
This does not authenticate App Store Connect or claim Apple approval.
"""
from pathlib import Path
from urllib.parse import urlparse
import argparse
from datetime import datetime, timezone
import json
import plistlib
import re
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument('app', type=Path)
parser.add_argument('--for-submission', action='store_true')
args = parser.parse_args()
app = args.app.resolve()
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
result = subprocess.run(['codesign', '-d', '--entitlements', ':-', str(app)], capture_output=True)
entitlements = plistlib.loads(result.stdout)
privacy = plistlib.loads((app / 'Contents/Resources/PrivacyInfo.xcprivacy').read_bytes())
signature = subprocess.run(['codesign', '-dv', '--verbose=4', str(app)], capture_output=True, text=True).stderr
executable = app / 'Contents/MacOS' / info['CFBundleExecutable']
architectures = subprocess.check_output(['lipo', '-archs', str(executable)], text=True).strip().split()
linked = subprocess.check_output(['otool', '-L', str(executable)], text=True)
privacy_reasons = {item['NSPrivacyAccessedAPIType']: set(item['NSPrivacyAccessedAPITypeReasons']) for item in privacy.get('NSPrivacyAccessedAPITypes', [])}
required = {'com.apple.security.app-sandbox', 'com.apple.security.files.user-selected.read-write',
            'com.apple.security.files.bookmarks.app-scope', 'com.apple.security.network.client'}
# Distribution signing may add identity entitlements.
identity_keys = {'com.apple.application-identifier', 'com.apple.developer.team-identifier', 'keychain-access-groups'}
feedback_types = {'NSPrivacyCollectedDataTypeEmailAddress', 'NSPrivacyCollectedDataTypeCustomerSupport',
                  'NSPrivacyCollectedDataTypeOtherDiagnosticData', 'NSPrivacyCollectedDataTypePhotosorVideos',
                  'NSPrivacyCollectedDataTypeOtherUserContent'}
collected = privacy.get('NSPrivacyCollectedDataTypes', [])
checks = {
    'shared_bundle_permissions': all(
        (p.stat().st_mode & 0o444) == 0o444 and not (p.stat().st_mode & 0o022)
        and (not (p.is_dir() or p == executable) or (p.stat().st_mode & 0o111) == 0o111)
        for p in [app, *app.rglob('*')]
    ),
    'bundle_id': info['CFBundleIdentifier'] == 'com.sparklecopy.mac',
    'version': bool(re.fullmatch(r'\d+\.\d+\.\d+', info['CFBundleShortVersionString'])) and str(info['CFBundleVersion']).isdigit(),
    'sandbox': entitlements.get('com.apple.security.app-sandbox') is True,
    'minimal_entitlements': set(entitlements) <= required | identity_keys and all(entitlements.get(key) is True for key in required),
    'license_notices': all((app / 'Contents/Resources' / name).is_file() for name in ('LICENSE', 'NOTICE')),
    'icon': (app / 'Contents/Resources/AppIcon.icns').stat().st_size > 1000,
    'no_tracking': privacy.get('NSPrivacyTracking') is False and privacy.get('NSPrivacyTrackingDomains') == []
    and all(item.get('NSPrivacyCollectedDataTypeTracking') is False for item in collected),
    'feedback_privacy_manifest': len(collected) == len(feedback_types)
    and {item.get('NSPrivacyCollectedDataType') for item in collected} == feedback_types
    and all(item.get('NSPrivacyCollectedDataTypeLinked') is True
            and item.get('NSPrivacyCollectedDataTypePurposes') == ['NSPrivacyCollectedDataTypePurposeAppFunctionality']
            for item in collected),
    'verify_resources': all((app / 'Contents/Resources' / name).is_file() for name in ('verify_locales.json', 'feedback_locales.json', 'sparkleai-verify.png')),
    'feedback_https_configuration': info.get('SparkleFeedbackBaseURL') == 'https://feedback.sparkleai.top'
    and 'NSAppTransportSecurity' not in info,
    'user_defaults_reason': privacy_reasons.get('NSPrivacyAccessedAPICategoryUserDefaults') == {'CA92.1'},
    'menu_bar_app': info.get('LSUIElement') is True,
    'languages': set(info.get('CFBundleLocalizations', [])) == {'zh-Hans', 'zh-Hant', 'en', 'ja', 'de', 'fr', 'es', 'ko', 'pt-BR', 'it', 'nl', 'ru'},
    'signature': subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], capture_output=True).returncode == 0,
    'hardened_runtime': 'runtime' in signature,
    'universal': set(architectures) == {'arm64', 'x86_64'},
    'minimum_macos': info.get('LSMinimumSystemVersion') == '15.0',
    'utilities_category': info.get('LSApplicationCategoryType') == 'public.app-category.utilities',
    'no_private_frameworks': '/PrivateFrameworks/' not in linked,
    'no_updater_framework': not any('sparkle.framework' in str(p).lower() for p in app.rglob('*')),
    'no_debug_entitlement': not entitlements.get('com.apple.security.get-task-allow', False),
}
url = urlparse(info.get('SparkleLegalURL', ''))
release_checks = {
    'legal_https_url_configured': url.geturl() == 'https://sparkleai.top/zh-Hans/legal/sparklecopy/',
    'distribution_signature': bool(re.search(r'^Authority=(?:Apple Distribution:|3rd Party Mac Developer Application:)', signature, re.M)),
    'embedded_distribution_profile': False,
}
profile_path = app / 'Contents/embedded.provisionprofile'
if profile_path.is_file():
    decoded = subprocess.run(['security', 'cms', '-D', '-i', str(profile_path)], capture_output=True)
    if decoded.returncode == 0:
        profile = plistlib.loads(decoded.stdout)
        profile_entitlements = profile.get('Entitlements', {})
        app_id = profile_entitlements.get('com.apple.application-identifier', '')
        release_checks['embedded_distribution_profile'] = (
            app_id.endswith('.' + info['CFBundleIdentifier'])
            and not profile.get('ProvisionedDevices')
            and not profile_entitlements.get('get-task-allow', False)
            and not profile_entitlements.get('com.apple.security.get-task-allow', False)
            and profile.get('ExpirationDate', datetime.min).replace(tzinfo=timezone.utc) > datetime.now(timezone.utc)
            and 'OSX' in profile.get('Platform', [])
        )
blockers = [name for name, passed in release_checks.items() if not passed]
report = {
    'app': str(app), 'checks': checks, 'structure_passed': all(checks.values()),
    'release_checks': release_checks, 'local_submission_prerequisites_passed': not blockers,
    'app_store_ready': False, 'local_submission_blockers': blockers,
    'not_verified': ['App Store Connect record and Bundle ID ownership', 'Legal URL reachability and policy content',
                     'Privacy questionnaire, age rating and export compliance', 'Support contact, screenshots and metadata',
                     'Distribution archive validation and upload', 'macOS 15/26 and Intel hardware validation',
                     'Long-running validation and App Review approval'],
}
(app.parent / 'app-store-validation.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(report, indent=2))
if not report['structure_passed'] or (args.for_submission and blockers):
    raise SystemExit(1)
