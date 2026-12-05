---
name: hcs-worktrees
description: Start independent work on a short-lived branch, resume another client's worktree, or check a linked worktree before cleanup.
---

# Branches and linked worktrees

## Start an independent change

1. Resolve the repository's tracker and scope. Record the issue reference, responsible owner, intended change and handoff location. Use the reference format returned for the designated tracker. Respect the issue's visibility in public branches and PRs.
2. Run `git worktree list --porcelain` and `git status --short --branch`. If the issue already has a worktree, coordinate with its owner and resume it. Give concurrent writers separate branches and directories.
3. Check the remote default branch (`git ls-remote --symref origin HEAD`) and its protection rules. Fetch the target and confirm its tracking ref. Record the full base SHA with `git rev-parse <remote-tracking-ref>`. If working offline, record the cached base and recheck before integration.
4. Create the worktree with `git worktree add -b <topic-branch> <new-directory> <base-sha>`. Use the repository's branch convention. Record the branch and base in the issue or branch handoff. Keep machine-specific paths in the local worktree inventory.

## Resume, review and integrate

Find the issue and its most recent branch handoff. Compare its recorded head with `git rev-parse HEAD`, inspect staged, unstaged and untracked files, and confirm who is writing. If the head moved, review intervening commits before continuing. Open a PR or MR against the recorded target and run the repository's validation commands. Record the tested SHA, result, open risks and next action. Reconcile shared state during review so another workstream's handoff survives the merge.

## Review cleanup

Run the bundled PowerShell 7 check from this skill directory. Pass the worktree root and the full remote-tracking ref for the actual integration target.

```powershell
./scripts/Get-HcsWorktreeStatus.ps1 -WorktreePath <directory> -TargetRef refs/remotes/origin/<target>
```

The check reads local Git state. Refresh the target ref and verify the merged PR or MR and its final source SHA with the provider. Obtain release from the worktree owner, then repeat the check with `-OwnerReleased`. `Candidate` means the local evidence supports removal. Missing, locked, dirty, detached or busy worktrees and worktrees with local-only content require review. Record the head, target SHA, owner and decision.

Use `get_merge_evidence` with the repository origin and PR number or project-local MR number. For private repositories, select authenticated access. Compare the returned source head to the worktree HEAD, verify the target branch and confirm the integration commit is reachable from its refreshed remote-tracking ref. A squash or rebase can produce different commit IDs. In that case inspect the integrated diff against the source changes. If the service is unavailable, obtain the same evidence from the provider. Preserve the worktree if the evidence is incomplete.

After approval for cleanup, recheck the worktree immediately and use `git worktree remove <directory>` for the named clean linked worktree. Treat branch deletion as a separate action. An offline or missing directory may belong to a disconnected volume. Coordinate with its owner before pruning registrations.
