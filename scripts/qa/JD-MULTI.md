# Bounded JD three-image route (dd220d5f51ec)

Use the main QA simulator 398BF641-FC1E-4A87-873B-6F675A5336AA and an independent
`/tmp/jobpal-dd220d5-build` derived-data directory. Set DEVELOPER_DIR explicitly;
never change global xcode-select. Prepare the synthetic fixtures with the existing
prepare_jd_matrix.py after verifying the LocalStorage provider metadata.

Run only LocalTrackerFlowUITests/testJDMultipleSystemFilesReorderRemoveAndRelaunch
while debugging this route. Every run needs a new result bundle and raw log.
The seven matrix tests remain enabled; date/SE are outside this execution.

The test records a full UUID company name, uses actual Files Selected states,
visits all three image previews, samples the original full-strength RGB checks,
and records the actual system return order S without assuming file-name order.
It captures trees and screenshots at import, preview open/close, save, home,
and both process restarts. Removal cancellation discards the draft and checks S;
then first-down/last-up/removal must leave [S1,S2] (zero-based indices), with JD
text intact after the second restart. Only that UUID record is deleted via UI.

Do not interpret missing offscreen Form rows or an unready sheet as missing files.
Historical matrix-multi-v3 stopped before Open when the Files browsing TabBar was
replaced by its selection toolbar. Historical final-main-v1 imported three colors;
its failure video also shows the first restarted preview still transitioning.
New debug-v2 evidence showed only C Selected before Open. Selection assertions now
make that boundary explicit. There is no demonstrated persistence defect justifying
an attachment storage change.

The isolated model regression
`testThreeImagesCancelRemovalThenReorderAndRemoveSurviveTwoReloads` checks bytes,
order, text, cancelled-draft non-persistence and removal cleanup in an independent
UserDefaults/documents root. Final regression must include the existing 123 model
cases and original three UI flows as well as this new case (127 total), and two
consecutive successful single-route executions on the actual final commit.
These selected tests do not certify the complete enabled suite or real devices.

Stop this route after its third failure and deliver the unmodified failures plus
a minimal reproduction. Evidence and final status are in the assigned external
deliverables/dd220d5f51ec directory. Independent QA remains 65b5f632f25a;
no release approval is implied by a draft PR or partial test results.
