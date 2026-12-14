# Script reference

Every script in the repository, with its parameters. Build and repository scripts run on a Windows host; the `Start-` scripts run in WinPE (or on a host for testing).

## src/Build-WinPEImage.ps1

Builds the ISO (and optionally a USB stick) and its build manifest. Needs the Windows ADK, the WinPE add-on, PowerShell 7.4 and an elevated session. `-WhatIf` runs the pre-flight only.

| Parameter | Meaning |
|---|---|
| `-WorkspacePath`, `-OutputPath` | Working folder and output folder for the ISO and `.build-manifest.json` |
| `-DriverPath` | NIC drivers to inject instead of the bundled `drivers/dell-ax/` set |
| `-PS7ZipPath`, `-PS7ZipSha256` | Use a local PowerShell 7 zip, verified against this hash, instead of downloading |
| `-PS7Version` | The PowerShell 7 version to download |
| `-AllowUnverifiedPS7` | Skip the SHA256 check (not recommended) |
| `-Brand` | One line of ASCII shown under the banner, for example your organisation name |
| `-ConfigPath` | A folder of per-engagement config files copied into `\Tools\config` in the image |
| `-InfrastructureFile` | Generate `validation-config.json` from an `infrastructure.yml` (needs `powershell-yaml`) |
| `-Unattended`, `-UnattendedCategories`, `-UnattendedExportTarget`, `-UnattendedFinalAction`, `-UnattendedRedact` | Build an image that runs without a console; needs `-InfrastructureFile`. See [Build the ISO](../getting-started/build.md#unattended-image) |
| `-ModulesPath` | Folder holding the vendored `AzStackHci.EnvironmentChecker`; default `tools/modules`. Run `scripts/Update-BeaconModules.ps1` first |
| `-BuildUSB`, `-UsbDriveLetter` | Also write a bootable USB stick (erases it) |

## src/Start-AzlBeacon.ps1

The boot menu. `-SkipNetworkBootstrap` skips the DHCP or static address step. `-Interactive` shows the menu even when the image carries `config\unattended.json`. `-UnattendedConfigPath` points at a different unattended settings file.

## src/Start-AzlValidation.ps1

The validation engine; the menu calls it, and it can run on a host. `-Plan` prints the values and their sources without testing.

| Parameter | Meaning |
|---|---|
| `-InfrastructureFile` | Read the engagement values from `infrastructure.yml` |
| `-ConfigPath`, `-ValidationConfigFile` | Folder with `validation-config.json` and `endpoints.json`; or a config file elsewhere |
| `-ResultsPath` | Where results go (default `X:\results` in WinPE, else `$env:TEMP`) |
| `-Categories` | Categories 1 to 6, for example `1,2,4` |
| `-SkipEnvironmentChecker`, `-SkipArc` | Skip category 5 or 6 |
| `-Region`, `-ProxyUrl`, `-ProxyBypass`, `-ArcGatewayFqdn` | Endpoint sweep settings |
| `-ArcSubscriptionId`, `-ArcTenantId`, `-ArcResourceGroup`, `-ArcNodeNames` | Scope for the Arc readiness checks |
| `-Redact` | Replace the domain, host names, serial numbers, GUIDs and IP addresses in the written results with tokens |
| `-ExportTo` | Also copy or post the results: a drive letter, a UNC folder or an https URL |
| `-PartialResultsPath` | Internal: write only the raw result list and exit, used when category 5 is delegated to Windows PowerShell 5.1 |

## src/Start-NetworkBootstrap.ps1

Boot-time address setup: waits for DHCP, else prompts for a static address, then checks the gateway, DNS and outbound HTTPS.

| Parameter | Meaning |
|---|---|
| `-DhcpWaitSeconds` | How long to wait for a lease (default 15) |
| `-StaticIp`, `-SubnetMask`, `-Gateway`, `-Dns`, `-AdapterName` | Apply this address without prompting (the unattended image passes the node's own) |
| `-NonInteractive` | Never prompt; report the network as not configured when there is no lease and no `-StaticIp` |
| `-SkipVerification` | Skip the gateway, DNS and HTTPS checks (air-gapped tests) |

## src/ConvertTo-BeaconValidationConfig.ps1

Converts an `infrastructure.yml` into `validation-config.json`. `-InfrastructureFile` (required), `-OutputPath`, `-SettingsPath` (a JSON file of Beacon's own settings such as `oem`, `arcGatewayFqdn`, `tlsInspectionHosts`, timeouts and `brand`), `-IncludeAzureTargets` (also write the subscription, tenant and resource group) and `-ShowSources` (print where each value came from).

## src/Convert-EndpointsToJson.ps1

Regenerates `src/config/endpoints.json` from the snapshots in `config/endpoints/learn/`. `-EndpointsDir`, `-OutputPath`, `-Refresh` (download the snapshots again first), `-Strict` (fail on any row it cannot read), `-Force` (overwrite). See [Endpoint list](endpoints.md).

## scripts/Update-BeaconModules.ps1

Verifies the vendored Environment Checker against `tools/modules/modules.lock.json` and its Microsoft signatures; exit code 0 means pinned and signed. `-Refresh` downloads the pinned version again, `-Version` picks another, `-UpdateLock` moves the pin after verification, `-SkipSignatureCheck` skips the Authenticode scan, `-ModuleRoot` changes the module folder.

## scripts/New-DriverManifest.ps1

Regenerates `drivers/driver-manifest.json` (SHA256 and INF metadata for each bundled driver). `-DriversRoot` and `-SetSource` (set name to origin text). Run it after changing any driver; the tests compare the manifest with the files.
