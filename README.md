# Virtualization Lab — Proxmox VE Type-1 Hypervisor

A Type-1 (bare-metal) hypervisor on dedicated hardware, hosting isolated Linux VMs and containers for security, OSINT, and networking practice — managed from my main workstation over the web UI, with snapshot-based recovery for safe testing.

> **Status:** Stable / in progress
> **Tools:** Proxmox VE, VirtualBox (Type-2, for comparison), Linux ISOs (Ubuntu, Kali, TraceLabs OSINT VM, RHEL), Windows Server (for Active Directory)

> **Opsec note:** All configs here are sanitized. Real IPs, hostnames, and credentials are redacted or replaced with placeholders. Values in `<angle brackets>` are examples to replace locally.

---

## Contents

1. [Summary](#1-summary)
2. [Architecture](#2-architecture)
3. [Why a Type-1 hypervisor](#3-why-a-type-1-hypervisor)
4. [Install & initial setup](#4-install--initial-setup)
5. [Creating a VM](#5-creating-a-vm)
6. [Snapshots & disposable environments](#6-snapshots--disposable-environments)
7. [Lessons learned](#7-lessons-learned)
8. [Outcome & next steps](#8-outcome--next-steps)

---

## 1. Summary

**Objective:** Install a Type-1 hypervisor to host isolated Linux VMs/containers and reach the server from my main computer via its web UI.

**What it does now:** Runs VMs for OSINT practice (e.g. Tracelabs OSINT VM), hosts the lab's Wazuh SIEM on my Parrot OS machine, and provides disposable, snapshot-protected environments for security and networking testing.

**Security relevance:** Disposable environments and snapshot-based recovery mean I can detonate, break, and reset VMs safely without risking my host or network — the same pattern used for malware analysis and safe tooling evaluation.

---

## 2. Architecture

```text
 Modem → pfSense Firewall → Router → Switch → Proxmox VE server
                                                   │
                                     VMs and containers

 Main Windows 11 workstation ──HTTPS :8006──> https://<PROXMOX_IP>:8006  (web management UI)
```

```mermaid
flowchart LR
    subgraph VB["VirtualBox VMs"]
        RHEL[RHEL]
        V[Kali]
        T[TraceLabs OSINT VM]
        U[Ubuntu]
        CSI[CSI Linux]
        WS[Windows Server 2022 - AD DS]
    end
    subgraph PVE["Proxmox VE"]
        W11[Windows 11 Pro VM]
        PK[Kali VM]
        UC[Ubuntu 26.04 containers]
    end
```

### Workload placement

| Hypervisor | Workload type | Systems |
|---|---|---|
| VirtualBox | VMs | RHEL, Kali, TraceLabs OSINT VM, Ubuntu, CSI Linux, Windows Server 2022 (AD DS) |
| Proxmox VE | VMs | Windows 11 Pro, Kali |
| Proxmox VE | Containers | Ubuntu 26.04 |

| Item | Lab value |
|---|---|
| Proxmox web UI | `https://<PROXMOX_IP>:8006` |
| Connection | Wired to the lab switch |
| Access from | Main workstation web browser |

---

## 3. Why a Type-1 hypervisor

The point of this lab was to learn the difference between Type-2 (VirtualBox, running on top of a desktop OS) and Type-1 (Proxmox, running directly on the hardware) — and *why* Type-1 helps: it uses a **separate machine's** CPU/RAM/disk to run workloads 24/7 instead of consuming my main client's resources, and it keeps lab VMs off my daily-driver OS entirely.

---

## 4. Install & initial setup

1. **Write the installer** — flash the Proxmox VE ISO to a USB stick (e.g. with Rufus/balenaEtcher) and boot the dedicated server from it.
2. **Install** — follow the graphical installer; set the management IP to a static address on the lab VLAN, e.g. `<PROXMOX_IP>/24`, gateway `<LAB_GATEWAY>`.
3. **First login** — from the workstation, browse to `https://<PROXMOX_IP>:8006` and sign in as `root`.
4. **(No-subscription repo)** — for a home lab, switch to the no-subscription repo and update:

```bash
# On the Proxmox host shell
sed -i 's/^deb/#deb/' /etc/apt/sources.list.d/pve-enterprise.list 2>/dev/null
echo "deb http://download.proxmox.com/debian/pve $(. /etc/os-release; echo $VERSION_CODENAME) pve-no-subscription" \
  > /etc/apt/sources.list.d/pve-no-subscription.list
apt update && apt -y dist-upgrade
```
5. **Increase Storage** —  Within the Datacenter tab of the ProxMox VE, remove the local-lvm storage disk by entering the console and running the [Increase-storage.sh](Increase-Storage.sh) file.

6. ***Hardware Protection** — Edit 2 files within ProxMox to protect the screen of the laptop running the server. Both of the files are [ProxMox-logind.conf](ProxMox-ligind.conf) located at /etc/systemd/logind.conf, and the [grub file](grub.conf) at /etc/default/grub within the VE console  
   
7. **Upload ISOs** — `Datacenter → <node> → local → ISO Images → Upload` (or download by URL) for each distro.

---

## 5. Creating a VM

Web UI: **Create VM**, or from the host shell with `qm`:

```bash
# Example: create and configure a VM, attach an uploaded ISO, then start it
qm create 110 --name ubuntu-wazuh --memory 4096 --cores 2 \
  --net0 virtio,bridge=vmbr0 --scsihw virtio-scsi-pci
qm set 110 --scsi0 local-lvm:40                      # 40 GB disk
qm set 110 --ide2 local:iso/<ubuntu-server.iso>,media=cdrom
qm set 110 --boot order=ide2                         # boot from ISO first install
qm start 110
```

After install, remove the ISO and set `--boot order=scsi0` to boot from disk.

---

## 6. Snapshots & disposable environments

Snapshots are the safety net that makes risky testing cheap to undo:

```bash
qm snapshot 110 clean-baseline --description "Fresh install, tools configured"
# ...break things, test malware/tooling...
qm rollback 110 clean-baseline                        # revert to the known-good state
qm delsnapshot 110 clean-baseline                     # remove when no longer needed
```

Take a `clean-baseline` snapshot right after a VM is provisioned and configured, then roll back to it after each experiment.

---

## 7. Lessons learned

| Issue | What happened | Fix |
|---|---|---|
| Some distros wouldn't install on Proxmox | A few Linux ISOs installed fine; others failed on the Proxmox server. | Reconfigured the install (BIOS vs. UEFI/OVMF, SCSI vs. SATA controller, display type) for the stubborn ones, or ran them in **VirtualBox** instead when Proxmox wasn't worth the fight. |
| Type-1 vs Type-2 confusion | Wasn't sure where each hypervisor fit. | Learned Type-1 (Proxmox) runs on bare metal and offloads work to a dedicated box; Type-2 (VirtualBox) runs on top of my desktop OS — handy for quick, throwaway VMs. |

**What I'd do differently:** Check Proxmox's documentation up front for how each Linux distro should be configured (machine type, controller, display) before fighting failed installs.

---

## 8. Outcome & next steps

A working Proxmox home server that hosts many VMs and containers for practicing Linux, security tooling, and business-space software — including the SIEM and (planned) Active Directory labs.

**Next:** templatize a hardened Linux base image (cloud-init), document a repeatable VM provisioning flow, and add scheduled snapshots/backups.
