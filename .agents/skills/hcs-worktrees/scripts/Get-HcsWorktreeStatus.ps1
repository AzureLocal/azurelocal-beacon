#Requires -Version 7.0
<#
.SYNOPSIS
    Inspect a worktree against a local snapshot of its integration target.
.DESCRIPTION
    Reports local evidence only. OwnerReleased records a release already obtained
    from the owner. TargetRef is the full remote-tracking ref verified for this issue.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WorktreePath,
    [Parameter(Mandatory)][ValidatePattern('^refs/remotes/[^/]+/.+')][string]$TargetRef,
    [switch]$OwnerReleased
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$root = (Resolve-Path -LiteralPath $WorktreePath).ProviderPath
function Read-Git {
    param([string[]]$Arguments)
    $value = & git --no-optional-locks --no-replace-objects -C $root @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Git could not read $($Arguments[0]) in the supplied worktree." }
    $value
}

$top = Read-Git @('rev-parse', '--show-toplevel')
if ([IO.Path]::GetFullPath($top) -ne [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($root))) {
    throw 'Supply the root directory of the worktree.'
}
$gitDir = Read-Git @('rev-parse', '--absolute-git-dir')
$common = Read-Git @('rev-parse', '--path-format=absolute', '--git-common-dir')
$head = Read-Git @('rev-parse', '--verify', 'HEAD^{commit}')
$null = Read-Git @('check-ref-format', $TargetRef)
$target = Read-Git @('show-ref', '--verify', '--hash', $TargetRef)
$branch = Read-Git @('rev-parse', '--abbrev-ref', 'HEAD')
$changes = @(Read-Git @('status', '--porcelain=v1', '--untracked-files=all', '--ignored=matching', '--ignore-submodules=none'))
$reasons = [Collections.Generic.List[string]]::new()
if ($gitDir -eq $common) { $reasons.Add('PrimaryWorktree') }
if (Test-Path -LiteralPath (Join-Path $gitDir 'locked')) { $reasons.Add('Locked') }
if ($branch -eq 'HEAD') { $reasons.Add('DetachedHead') }
if ($branch -ceq ($TargetRef -replace '^refs/remotes/[^/]+/','')) { $reasons.Add('IntegrationBranch') }
if ($changes.Count) { $reasons.Add('LocalChangesOrFiles') }
foreach ($marker in @('MERGE_HEAD','CHERRY_PICK_HEAD','REVERT_HEAD','BISECT_START','rebase-merge','rebase-apply','sequencer')) {
    if (Test-Path -LiteralPath (Join-Path $gitDir $marker)) { $reasons.Add('GitOperationInProgress'); break }
}
& git --no-replace-objects -C $root merge-base --is-ancestor $head $target
switch ($LASTEXITCODE) {
    0 { }
    1 { $reasons.Add('HeadOutsideTargetHistory') }
    default { throw 'Git ancestry check failed.' }
}
if (!$OwnerReleased) { $reasons.Add('OwnerReleasePending') }
[pscustomobject]@{
    Branch = $branch
    Head = $head
    TargetRef = $TargetRef
    TargetCommit = $target
    Status = if ($reasons.Count) { 'Review' } else { 'Candidate' }
    Reasons = $reasons.ToArray()
}
