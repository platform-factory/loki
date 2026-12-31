# Work on loki

When you work in this repository, do the following:

1. Read [`README.md`](README.md).
2. Run `bash tests/check.sh`.
3. Report any checks that couldn't run.

This repository holds our settings for Loki, not Loki itself. Its namespace is `observe`. Its entry in `platform-apps` is `observe/loki.yaml`. The `platform-config` repository, not this one, decides what Loki can store and who can call it.

Release by pull request, to shared-nonprod first. Keep credentials out of Git, and leave the clusters and cloud accounts untouched.
