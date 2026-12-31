"""Package an official signed build. Never creates or publishes a GitHub Release."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys
from appcast import REPO, make_feed
from build import ROOT, identity, output, run, verify

def notarize(item, work, kind):
    profile = os.environ['NOTARY_PROFILE']
    result = subprocess.check_output(['xcrun','notarytool','submit',item,'-p',profile,
                                      '--wait','--output-format','json'])
    (work/(kind+'.json')).write_bytes(result)
    info = json.loads(result)
    print(kind, info['status'], flush=True)
    if info['status'] != 'Accepted':
        run('xcrun','notarytool','log',info['id'],'-p',profile,work/(kind+'-log.json'))
        raise SystemExit('Notarization failed.')

def staple(path):
    run('xcrun','stapler','staple',path)
    run('xcrun','stapler','validate',path)

def package(work):
    app = work/'SparkleCopy.app'
    if output('git','status','--porcelain') or (work/'commit').read_text().strip() != output('git','rev-parse','HEAD'):
        raise SystemExit('Use the clean release checkout used for this build.')
    verify(app, True)
    meta = plistlib.loads((app/'Contents/Info.plist').read_bytes())
    version = meta['CFBundleShortVersionString']
    stem = f'SparkleCopy-{version}-universal'
    dest = work/'assets'
    dest.mkdir()
    upload = work/'notarization.zip'
    run('ditto','-c','-k','--keepParent',app,upload)
    notarize(upload, work, 'app')
    staple(app)
    run('spctl','-a','-t','exec','-vv',app)
    verify(app, True)
    archive = dest/(stem+'.zip')
    run('ditto','-c','-k','--keepParent',app,archive)
    dmg = dest/(stem+'.dmg')
    run('dmgbuild','-s',ROOT/'scripts/dmg-settings.py','-D','app='+str(app),'SparkleCopy',dmg)
    run('codesign','-s',identity(True),'--timestamp','-i','com.sparklecopy.mac.diskimage',dmg)
    notarize(dmg, work, 'dmg')
    staple(dmg)
    run('codesign','--verify','--strict',dmg)
    run('spctl','-a','-t','open','--context','context:primary-signature','-vv',dmg)
    url = f'{REPO}/releases/download/v{version}/'
    notes = make_feed(app,archive,url+archive.name)
    files = [dmg,archive,dest/'appcast.xml']
    (dest/'SHA256SUMS').write_text(''.join(
        hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.name+'\n' for f in files))
    (work/'notes.md').write_text(
        f'**[Download for macOS · 下载 macOS 安装包]({url}{dmg.name})**\n\n'
        'macOS 15+ · Apple silicon & Intel · Developer ID · Apple notarized\n\n'
        'Open the DMG and drag SparkleCopy to Applications. The ZIP is for the in-app updater.\n\n'
        '打开 DMG，将 SparkleCopy 拖入「应用程序」。ZIP 供应用内更新使用。\n\n'
        f'[Migration guide · 换版指南]({REPO}/blob/v{version}/docs/MIGRATION.md)\n\n'
        +notes['en']+'\n\n'+notes['zh-Hans']+'\n')
    print(dest)

if __name__ == '__main__':
    package(Path(sys.argv[1]).resolve())
