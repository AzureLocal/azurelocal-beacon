# Boot and run

## Boot via BMC virtual media (Dell iDRAC example)

1. Open the BMC web console and go to **Virtual Console > Virtual Media**.
2. Map `azl-beacon-<version>-<date>.iso` as CD/DVD.
3. Set a one-time boot to **Virtual CD/DVD** (UEFI).
4. Power on or reboot the node.
5. WinPE loads and the Beacon menu appears (the 30 to 60 seconds this is expected to take is an estimate: no image has been booted yet).

## Boot from USB

```powershell
.\src\Build-WinPEImage.ps1 -BuildUSB -UsbDriveLetter F     # erases F:
```

or write the ISO with a UEFI-capable tool, then one-time boot from the USB device.

## Unattended run (no console)

A remote run through BMC virtual media has nobody at the console, so the image can run on its own. Build it with the unattended option
([Build the ISO](build.md#unattended-image)) and the node, on boot:

1. starts WinPE and Beacon without showing the menu;
2. finds its own entry in the baked nodes list (management MAC address, else BIOS serial number) and applies that static address, with no prompt;
3. runs the baked categories (default 1, 2, 4, 5; category 6 needs an interactive Azure sign-in and is not allowed);
4. exports the results to the baked target, retrying three times;
5. only after a successful export shuts down (default) or reboots.

If the export fails, the node does not shut down: it stays up and shows the menu so the results (still in `X:\results\`) can be exported by hand.
`X:\results\unattended-status.json` records the node matched, the result file, the export outcome and the final action.
If no node in the list matches the machine, Beacon uses DHCP only and says so. A boot of an image built without the unattended option
shows the menu as before; `Start-AzlBeacon.ps1 -Interactive` forces the menu on an unattended image.

The unattended run tests the node's own network, which is the point of running Beacon on the node: a run from a management host does not do that.

## What happens at boot

```text
wpeinit                    <- WinPE network stack init
startnet.cmd               <- tries PowerShell 7 from X:\Tools, falls back to Windows PowerShell 5.1
  Start-AzlBeacon.ps1      <- menu
    Start-NetworkBootstrap <- DHCP detect, or a prompted static address (validated)
    Menu                   <- AD / Local Identity / Networking+Firewall / Full sweep / Arc / Export / Settings
```

An unattended image skips the menu: see above.

## Network bootstrap

Beacon waits 15 seconds for a DHCP lease. If none arrives you are asked for:

| Prompt | Example |
|---|---|
| IP address | `192.0.2.50` |
| Subnet mask | `255.255.255.0` |
| Default gateway | `192.0.2.1` |
| Primary DNS | `192.0.2.10` |

Each value is validated (dotted quad, contiguous mask); invalid input applies nothing. The address is only for Beacon; it has nothing to do with
how the cluster nodes will be addressed later.

## Results

Saved to `X:\results\` for the WinPE session: `.json`, `.log`, `.html`.

> [!WARNING]
> **Results are lost on reboot.** Use menu option **8**: a USB drive letter, an SMB share (`\\server\share`) or an HTTPS URL, with an optional redaction.
> From a command prompt, `Start-AzlValidation.ps1 -ExportTo E -Redact` does the same.

Walkthrough with sample output: [Walkthrough](walkthrough.md).
