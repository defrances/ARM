# QEMU, TCG, and KVM lab

Small stand on this PC (Windows + Ubuntu 24.04 WSL2) to see three different mechanisms, and the failures that get them mixed up.

Run from the repository root inside Ubuntu on WSL2, where `/dev/kvm` exists:

```bash
bash scripts/lab.sh
```

Logs land in `out/`. Read `out/SUMMARY.md` after a run.

## Three mechanisms

User mode (`qemu-x86_64-static`, `qemu-aarch64-static`) runs one ELF. Guest syscalls become host syscalls. There is no virtual machine, no guest kernel, and no KVM switch. `03-user-qemu-aarch64-tcg` is the same shape as an aarch64 binary under `qemu-aarch64-static` in a CI image: translation is TCG, the host kernel stays x86_64.

System mode (`qemu-system-*`) boots a kernel and an initramfs. The guest has its own `/proc`. The Alpine virt kernels in `kernels/` are downloaded on first run. The init script prints `LAB_BOOT_OK` and then reboots.

TCG is QEMU's Tiny Code Generator. It translates guest instructions to host instructions while the guest runs. `-machine accel=tcg` is the software path. An aarch64 system guest on this x86 machine can only run this way.

KVM is the Linux Kernel-based Virtual Machine interface (`/dev/kvm`). It runs a guest of the same instruction set on the real CPU. Here that is an x86_64 guest inside WSL2, with nested VT-x. `-cpu host` is a KVM option: it exposes the host CPU model. TCG rejects it.

## What the numbered runs are for

| Run | What it shows |
| --- | --- |
| 01 | Native x86_64 hello, no QEMU |
| 02 | Same binary under qemu-x86_64. Still TCG, visibly slower |
| 03 | aarch64 hello under qemu-aarch64-static |
| 04 | `-accel kvm` is not a user-mode option |
| 05 | x86 system guest, TCG, `-cpu qemu64` |
| 06 | Same guest, KVM, `-cpu host` |
| 07 | `-cpu host` together with TCG, expected to fail |
| 08 | aarch64 system guest with KVM, expected to fail on an x86 host |
| 09 | aarch64 system guest with TCG, the path that actually boots |
| 10 | `console=ttyS0` on the virt machine. The serial log stays empty; QEMU still exits when the guest reboots |
| 11 | PC firmware and no kernel, lab marker never appears |

## Failures worth remembering

KVM is a device node with mode `crw-rw---- root:kvm`. A user who is not in group `kvm` gets `Permission denied` on `/dev/kvm`, and QEMU then reports that the accelerator is not usable. This distro user was added to `kvm`. A new WSL session is required before the group is visible. `out/00-host.log` records `id` and whether `/dev/kvm` opened.

KVM does not translate an aarch64 guest onto an x86 CPU. The Ubuntu `qemu-system-aarch64` binary on this amd64 distro does not even include a KVM accelerator (`invalid accelerator kvm`). Falling through to TCG is a different, slower machine. Do not read a TCG boot time as the speed of real ARM hardware.

`-cpu host` without KVM fails. The host model is not a TCG CPU model.

The serial console name is part of the machine. `pc` uses `ttyS0`. `virt` (aarch64) uses `ttyAMA0`. With the wrong name the log file stays empty. QEMU can still exit, because the guest reboots on a UART you are not reading.

The guest and the kernel share that serial port. A `printf` can sit on the same line as a kernel message. `init.c` line-buffers stdout so the lab markers stay readable.

`/init` has to be a static binary of the guest ISA. A shell script returns `Failed to execute /init (error -2)` when `/bin/sh` is missing. An x86 BusyBox in the archive cannot be `/init` for the aarch64 kernel. The script builds two initramfs images for that reason.

Wall-clock time of the whole QEMU process is mostly firmware and kernel startup. Compare `LOOP elapsed_ms` inside the guest, or the user-mode hello, when you want to see TCG against KVM. Do not treat either number as the speed of a real device.

User mode never booted a guest OS. A green `hello arch=aarch64` does not mean a virtual machine came up.

WSL2 KVM is nested under the Windows hypervisor. It can be absent on another machine (`/dev/kvm` missing, `nested` not `Y`) even when QEMU is installed. This stand records the sysfs flag instead of assuming it.

## Files

- `guest/hello.c` is the user-mode program, built twice (x86_64 and aarch64, static).
- `guest/init` is the system-mode `/init`.
- `scripts/lab.sh` downloads kernels, builds `out/initrd.cpio.gz`, and runs the cases.
- `kernels/` is the Alpine virt kernel cache.

## First run on this PC

Host: Ubuntu 24.04 in WSL2, nested VT-x, `/dev/kvm` opened after the user was added to group `kvm`.

Same hello loop, wall time: native x86_64 0.060 s, `qemu-x86_64-static` 0.230 s, `qemu-aarch64-static` 0.276 s.

Same guest loop inside the system VM: TCG `-cpu qemu64` reported `QEMU Virtual CPU version 2.5+` and `elapsed_ms=69`. KVM `-cpu host` reported `Hypervisor detected: KVM`, `13th Gen Intel(R) Core(TM) i7-13700H`, and `elapsed_ms=7`. The aarch64 TCG guest reported CPU implementer `0x41`, part `0xd03` (Cortex-A53), and `elapsed_ms=81`.

The whole x86 QEMU process took about 5.7 s with TCG and 5.0 s with KVM. That gap is small because SeaBIOS and Linux startup dominate it.
