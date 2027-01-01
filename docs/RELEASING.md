# Releasing SparkleCopy

Use a clean checkout on macOS with full Xcode, Python 3, a Developer ID Application identity, a notarytool Keychain profile and the existing Sparkle signing account for com.sparklecopy.mac. Never replace the update public key during a routine release. Keep signing credentials and recovery material outside Git and CI.

1. Increase the version and build number in Resources/Info.plist. Update the 12 sets of notes in Sources/SparkleCopy/DistributionResources/Distribution.json. Verify third-party notices and the public key. Keep Package.swift, Package.resolved and scripts/prepare-framework.sh in sync. Regenerate the project, test and commit. Use the same commit for builds, CI and the tag.
2. Install dmgbuild 2.0.0 in an isolated Python environment. Set NOTARY_PROFILE to the name of the local Keychain profile. When multiple Developer ID identities exist, select one via SPARKLECOPY_SIGN_IDENTITY. Choose a new build directory on a local Mac volume.

    umask 022
    python3 scripts/generate-xcode-project.py
    git diff --exit-code
    swift test
    python3 -B scripts/build.py --release output/release
    output/release/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
    output/release/SparkleCopy.app/Contents/MacOS/SparkleCopy --audit-checks
    python3 -B scripts/release.py output/release

3. Build in a private directory with standard app permissions (755 for directories and executables, 644 for data). If the build reports owner-only files, start again in a new directory with the mask above. Inspect both notarization reports. Stapling changes the DMG bytes, so publish checksums only after stapling. Check the installed DMG copy and the extracted ZIP separately with stapler, codesign and Gatekeeper. Rehearse an upgrade in an isolated installation. Verify cancellation, failed signature, offline behavior and library integrity.
4. Once CI passes, prepare a draft at the exact commit with a v-prefixed version tag and the generated notes.md. Upload only the four files in assets. Check SHA256SUMS after re-downloading. Keep appcast.xml attached to every stable release. Previews must never become Latest.
5. Publish as Latest. Recheck anonymous downloads and the signed feed at https://github.com/Tang1206cc/SparkleCopy/releases/latest/download/appcast.xml using the previous build. Set `tag` to the published version including its `v` prefix. Run `bash scripts/check-release.sh "$tag" --latest` to compare the live feed with the verified release. Omit `--latest` when checking a historical release from its own checkout. Keep published bytes unchanged. For an incident, stop rollout, restore a previously verified Latest if available and ship corrections with higher version and build numbers. Never instruct users to bypass signature validation.
