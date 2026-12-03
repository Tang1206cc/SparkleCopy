#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p output
app_path="${SPARKLECOPY_APP_PATH:-$PWD/output/SparkleCopy.app}"
product_path="$PWD/output/Build/Build/Products/Release/SparkleCopy.app"
# Never replace or re-sign a running app, including the Xcode product.
python3 - "$app_path" "$product_path" <<'CHECK_RUNNING'
from pathlib import Path
import subprocess, sys
protected = {str(Path(p).resolve() / 'Contents/MacOS/SparkleCopy') for p in sys.argv[1:]}
for line in subprocess.check_output(['ps', '-axo', 'pid=,comm='], text=True).splitlines():
    parts = line.strip().split(maxsplit=1)
    if len(parts) == 2 and parts[1] in protected:
        sys.exit('Quit the running SparkleCopy at the requested output or Xcode product before building.')
CHECK_RUNNING
swift scripts/make-icon.swift output/AppIcon.iconset
iconutil -c icns output/AppIcon.iconset -o Resources/AppIcon.icns
identity="${SPARKLECOPY_SIGN_IDENTITY:-$(python3 - <<'PY'
import subprocess,re,sys
text=subprocess.check_output(['security','find-identity','-v','-p','codesigning'],text=True)
identities=re.findall(r'\b([A-F0-9]{40}) "Apple Development:[^"\n]+"',text)
if len(identities)!=1:
 sys.exit('Set SPARKLECOPY_SIGN_IDENTITY to one valid signing identity.')
print(identities[0])
PY
)}"
if [[ "$identity" == '-' ]]; then
    print -u2 'A stable signing identity is required.'
    exit 1
fi
xcodebuild -project SparkleCopy.xcodeproj -scheme SparkleCopy -configuration Release \
  -derivedDataPath output/Build CODE_SIGNING_ALLOWED=NO build > output/xcode-build.log 2>&1
# System Settings can relaunch the registered build product after granting input
# access. Give that product the same sandbox identity before copying it out.
# A build started with a private umask can otherwise install an app that
# only its builder can launch from the shared Applications directory.
chmod -R a+rX,go-w "$product_path"
codesign --force --options runtime --entitlements Resources/SparkleCopy.entitlements --sign "$identity" "$product_path"
ditto "$product_path" "$app_path"
chmod -R a+rX,go-w "$app_path"
codesign --verify --deep --strict "$app_path"
python3 scripts/validate-app-store.py "$app_path"
print "Built: $app_path"
