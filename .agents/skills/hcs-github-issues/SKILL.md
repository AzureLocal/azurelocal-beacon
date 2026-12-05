---
name: hcs-github-issues
description: Triage, plan and link work in the designated GitHub Issues repository and organization Project for a governed GitHub-tracked repo.
---

# GitHub issue workflow

1. Resolve the repository's tracker and confirm it uses GitHub Issues. Verify the owner, visibility and issue destination before any write. A solution can track several code repos in one private issue repo. A historical link to another tracker can help identify existing records.
2. Search the destination for the same work, including closed issues and historical ADO backlinks. Reuse a confirmed match. For an authorized new issue, describe the outcome, acceptance criteria, affected repo and dependencies. For a bug include observed and expected behavior plus the evidence needed to validate a fix. Keep private details within the approved audience.
3. Apply the repository's issue type and configured Project fields. Assign status, priority, milestone and owner where the project defines them. For larger deliveries link a parent to independently trackable child issues. Keep the authoritative backlog in GitHub throughout the work.
4. Link the actual issue from the branch handoff and PR. Use `#<number>` in the issue repo and `owner/repo#<number>` across repos when visible to the reader. Use a closing reference for work that satisfies the acceptance criteria. Use a plain link for partial progress. Retain historical ADO links in migrated records.
5. Verify the returned issue URL, intended destination, effective visibility, Project placement where configured, and final issue state after the PR merges. If a request was interrupted, look up its result before retrying.

For a tracker cutover, consult the `work-item-sync` standard. Check the pinned workflow source and its hosted state for both action-based and direct REST mirrors. Record the writer and the final source revision in the migration ledger before resuming intake on GitHub.
