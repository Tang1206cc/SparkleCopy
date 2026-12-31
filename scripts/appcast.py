"""Sign a final ZIP and write a signed Sparkle feed with embedded plain text notes."""
import json
from pathlib import Path
import plistlib
import xml.etree.ElementTree as ET
from build import ROOT, run, output

REPO = 'https://github.com/Tang1206cc/SparkleCopy'
ACCOUNT = 'com.sparklecopy.mac'

def make_feed(app, archive, url):
    info = plistlib.loads((app/'Contents/Info.plist').read_bytes())
    tools = ROOT/'output/SparkleSDK/bin'
    if output(tools/'generate_keys', '--account', ACCOUNT, '-p') != info['SUPublicEDKey']:
        raise SystemExit('The update signing key does not match the app.')
    sign = [tools/'sign_update','--account', ACCOUNT]
    signature = output(*sign, '-p', archive)
    run(*sign, '--verify', archive, signature)
    version = info['CFBundleShortVersionString']
    contents = json.loads((app/'Contents/Resources/Distribution.json').read_text())
    notes = {code: row['notes'] for code,row in contents.items()}
    if set(notes) != set(info['CFBundleLocalizations']):
        raise SystemExit('Release notes are incomplete.')
    rss = ET.Element('rss', {'version':'2.0',
        'xmlns:sparkle':'http://www.andymatuschak.org/xml-namespaces/sparkle',
        'xmlns:sparkleai': REPO})
    channel = ET.SubElement(rss, 'channel')
    ET.SubElement(channel, 'title').text = 'SparkleCopy'
    ET.SubElement(channel, 'sparkle:bundleIdentifier').text = info['CFBundleIdentifier']
    item = ET.SubElement(channel, 'item')
    ET.SubElement(item, 'title').text = 'SparkleCopy ' + version
    ET.SubElement(item, 'sparkle:version').text = info['CFBundleVersion']
    ET.SubElement(item, 'sparkle:shortVersionString').text = version
    ET.SubElement(item, 'sparkle:minimumSystemVersion').text = info['LSMinimumSystemVersion']
    ET.SubElement(item, 'description', {'sparkle:format':'plain-text'}).text = notes['en']
    ET.SubElement(item, 'sparkleai:localizedNotes').text = json.dumps(notes,ensure_ascii=False)
    ET.SubElement(item, 'enclosure', {'url':url,'length':str(archive.stat().st_size),
                                     'type':'application/octet-stream','sparkle:edSignature':signature})
    feed = archive.parent/'appcast.xml'
    ET.ElementTree(rss).write(feed, encoding='utf-8', xml_declaration=True)
    run(*sign, feed)
    run(*sign, '--verify', feed)
    return notes
