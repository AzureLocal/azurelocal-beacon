#Requires -Version 7.0
<#
.SYNOPSIS
    Return a credential-free Governance MCP repository reference from a local checkout.
.DESCRIPTION
    Reads the configured fetch remote locally. A linked
    worktree resolves using the same remote as its main checkout.
#>
[CmdletBinding()]
param(
    [string]$Path = '.',
    [ValidatePattern('^[A-Za-z0-9_][A-Za-z0-9_.-]*$')][string]$Remote = 'origin'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$value = & git -C (Resolve-Path -LiteralPath $Path).ProviderPath remote get-url $Remote 2>$null
if ($LASTEXITCODE -ne 0 -or !$value) { throw 'The checkout has no readable fetch remote for the supplied name.' }
if ($value -match '^git@(github\.com|gitlab\.com):([\w./-]+)$') {
    $value = 'https://' + $Matches[1] + '/' + $Matches[2]
}
if ($value -match '^git@ssh\.dev\.azure\.com:v3/hybridcloudsolutions/platform(?:%20| )engineering/platform(?:%20| )engineering$') {
    return 'https://dev.azure.com/hybridcloudsolutions/platform%20engineering/_git/platform%20engineering'
}
$uri = $null
if (![uri]::TryCreate($value, [UriKind]::Absolute, [ref]$uri) -or
    $uri.Scheme -notin @('https','ssh') -or !$uri.IsDefaultPort -or $uri.Query -or $uri.Fragment) {
    throw 'Unsupported fetch remote format.'
}
$repoPath = $uri.AbsolutePath.Trim('/').ToLowerInvariant() -replace '\.git$',''
switch ($uri.DnsSafeHost.ToLowerInvariant()) {
    'github.com' {
        if ($repoPath -notmatch '^[\w.-]+/[\w.-]+$' -or $repoPath.StartsWith('heritage-tech/')) { throw 'GitHub repository outside the permitted lookup scope.' }
    }
    'gitlab.com' {
        if ($repoPath -notmatch '^tierpoint/prodtech/hybrid-cloud/(?:[\w.-]+/)*[\w.-]+$') { throw 'GitLab namespace outside the permitted lookup scope.' }
    }
    'dev.azure.com' {
        if ($repoPath -ne 'hybridcloudsolutions/platform%20engineering/_git/platform%20engineering') { throw 'Unregistered Azure Repos location.' }
    }
    default { throw 'Unsupported Git provider.' }
}
'https://' + $uri.DnsSafeHost.ToLowerInvariant() + '/' + $repoPath
