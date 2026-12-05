# Agent instructions

For a code change in an Orca-managed worktree, or when given an Orca Task and Dispatch ID, read and follow `C:/Users/Rick/AppData/Roaming/orca/shared/orchestration.md`. It contains the model, effort, and worker routing rules.

## Releases

Once authorized to publish, push the version tag and wait for the release workflow to succeed and upload `MacKeys.zip`. Draft concise English notes covering user-facing changes since the previous published tag, including upgrade steps when needed. Update that release with `gh release edit TAG --notes-file FILE`, preserving its asset, then verify the published notes and ZIP.
