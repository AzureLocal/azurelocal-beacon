# Overview

AzL Beacon is a WinPE bootable diagnostic image that validates Azure Local deployment readiness before any operating system is installed
on the target nodes. The ISO has not yet been built and booted (platform item azurelocal-beacon#5), so this describes the intended behaviour of the scripts, not a verified run. It targets Azure Local 12.2611 (latest; newest build checked 12.2611.1004.12, OS build 26100.34029, available 2026-12-10, per [Azure Local release information](https://learn.microsoft.com/azure/azure-local/release-information-23h2?view=azloc-2611)). The endpoint snapshots were fetched for 12.2609 and kept unchanged: the 2611 release notes add no endpoint. The bundled Environment Checker is 10.2605.0.2006.

## How it works

1. Boot the Beacon ISO on any machine on the management network, or on the target node itself via BMC virtual media or USB.
2. The image detects an address (DHCP) or prompts for one, and verifies gateway, DNS and outbound HTTPS.
3. A menu offers the validation paths: Active Directory, Local Identity, Networking and Firewall, full sweep, Arc readiness.
4. Checks run, results are saved to `X:\results\` as JSON, log and HTML, and a PASS/FAIL verdict is shown.
5. Export the results (USB, SMB share or HTTPS) before rebooting.

With no one at the console, build the image with `-Unattended` instead: it picks the node's own static address from the baked nodes list, runs the baked categories, exports the results and only then shuts down or reboots ([Boot and run](boot.md#unattended-run-no-console)).

## Why use it

- **No OS required**: runs from WinPE; nodes do not need to be provisioned.
- **No domain join, no licensing.**
- **Region aware**: the endpoint sweep uses the per-region lists Microsoft Learn links to, with proxy and Arc gateway modes.
- **Both identity paths**: AD-joined and AD-less (Local Identity).
- **Azure side too**: resource providers and Arc roles are checked over REST with a device-code sign-in, nothing stored.
- **Bring your own drivers**: Dell AX 16G NIC drivers are bundled; other hardware via `-DriverPath`.

There is deliberately no drive or disk check.

## Output

`X:\results\validation-<timestamp>.json` (schema in [Results schema](../reference/results-schema.md)), a `.log` and an `.html` report, and
console lines with `[PASS]` / `[FAIL]` / `[WARN]` / `[SKIP]` per test.

> [!NOTE]
> **Results persist for the session only.** WinPE runs in RAM. Use menu option 8 (or `-ExportTo`) before rebooting.

## Standalone and in the end-to-end flow

**Standalone.** Beacon needs no input from another tool. Boot the image, choose a path from the menu and type the values (domain, domain controllers, region, proxy). It reads and writes no `infrastructure.yml`.

**In the flow.** Beacon sits after Trailwright and hardware discovery and before ZTP and the deployment:

```text
Surveyor -> Trailwright (writes infrastructure.yml) -> hardware discovery -> Beacon -> ZTP -> toolkit OS configuration, gate, ARM deploy -> Ranger / Sonar
```

- **Reads (build time or on a Windows host):** the engagement's `infrastructure.yml` (schema 5), with `-InfrastructureFile` on `Build-WinPEImage.ps1`, `ConvertTo-BeaconValidationConfig.ps1` and `Start-AzlValidation.ps1`. Needs the `powershell-yaml` module; `-Plan` shows what would be tested and where each value came from. WinPE has no YAML parser, so the values are baked into the image.
- **Writes:** only its results (`validation-<timestamp>.json`, a log and an HTML report). With `-InfrastructureFile` they go next to the hardware discovery files, which Sonar's Discovery view reads. Never to `infrastructure.yml`.
- **Failures:** fix the environment (DNS, NTP, firewall, Active Directory, Azure) and run again; change the file only when the plan itself was wrong. The full table of inputs and outputs is in the [README](https://github.com/AzureLocal/azurelocal-beacon#where-beacon-fits-in-the-azure-local-tool-chain).

See [Script reference](../reference/scripts.md) for every script and parameter.

## Next

- New to it? [Walkthrough](walkthrough.md) shows a complete run with sample output.
- First build? [Build and first-boot verification](verify-build.md).
