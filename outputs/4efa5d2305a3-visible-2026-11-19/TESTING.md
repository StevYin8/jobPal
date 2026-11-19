# Verification commands and scope

All commands ran from the verified 4efa5d2305a3 worktree. Per-process DEVELOPER_DIR is `/Volumes/Extra/Applications/Xcode.app/Contents/Developer`; no global Xcode selection was changed. Xcode 26.6, iOS Simulator 26.5 (23F77), arm64.

The final build uses `xcodebuild -project JobPal-Ios/JobPal.xcodeproj -scheme JobPal -configuration Debug -destination 'platform=iOS Simulator,id=F51A9406-86A2-4346-BADC-9B32E94480FD' -derivedDataPath .local/4efa-visible/DerivedData -resultBundlePath .local/4efa-visible/evidence/final-build-v6.xcresult -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO build-for-testing`.

The complete scheme run uses `xcodebuild -xctestrun .local/4efa-visible/DerivedData/Build/Products/JobPal_JobPal_iphonesimulator26.5-arm64.xctestrun -destination 'platform=iOS Simulator,id=37366ADF-00EC-4F7A-962E-562CAB8E00D5' -resultBundlePath .local/4efa-visible/evidence/full-regression-v5.xcresult -parallel-testing-enabled NO test-without-building`. The generated plist contains JobPalTests and JobPalUITests, with no OnlyTestIdentifiers or SkipTestIdentifiers.

The SE matrix uses the same immutable compiled build and the dedicated SE destination, scoped to the four LocalTrackerFlowUITests/testVisualMatrix methods listed in execution-plan.json. This is additional compact-device coverage, separate from the complete scheme run.

All theme changes, record creation, selection, cancel/save, result recording, search, import/export and deletion use the real app/native UI. Test launch arguments only choose Chinese locale and the maximum Dynamic Type category. The test checks the selected theme and tab. Known synthetic QA row prefixes are cleaned through real confirmations on these dedicated simulators; unrecognized rows cause a test failure rather than deletion.

Native-import setup: nonpersonal TXT/PDF/PNG inputs were physically copied to the dedicated devices' LocalStorage Files provider. The two repository JoJo scene PNGs were added to the regular device's Photos library with simctl addmedia. This makes real documents available to the pickers; it does not bypass import or inject product state. fixture-inputs.json records file sizes and hashes. Neither the product database nor simulator permission settings were erased. Only the test-runner app was uninstalled between builds to prevent stale test discovery.

Summaries and test trees were read with `xcresulttool get test-results summary` and `tests`; attachments were exported with `xcresulttool export attachments`. Screenshot copies are byte-identical originals, mapped by screenshot-manifest.json. Raw bundles, commands and logs remain inside `.local/4efa-visible/evidence/`.

These results do not certify physical devices, complete VoiceOver gestures, notification delivery, system Calendar authorization/save, every data-state/theme/font combination, independent QA or release. Interruption and failure bundles are retained but excluded from final pass counts.
