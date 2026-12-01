// The commit this build of rille was made from.
//
// In the repository this is `None`. Right after checkout, before the
// build, the publish workflow runs `scripts/stamp-build-commit.sh`, which
// overwrites this file with the commit being published, so a published
// version names its commit. Never commit a stamped file: a test fails when the stamped commit
// is not the checkout's `HEAD`.

///|
let build_commit : String? = None
