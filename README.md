# QEMU, TCG, and KVM lab

Small stand on this PC (Windows + Ubuntu 24.04 WSL2) to see three different mechanisms, and the failures that get them mixed up.

## How to run

Run the scripts in the Ubuntu 24.04 WSL2 distro, from the repository root. Git Bash on Windows is the wrong shell: it has no `gcc`, `busybox`, or `qemu-system-*`, every case exits 127, and `python3` hits the Microsoft Store alias.

From PowerShell, open that distro and go to the checkout. A path on `D:` is `/mnt/d/...` inside WSL:

```bash
wsl -d Ubuntu-24.04
cd /mnt/d/ARMRepo/ARM/ARM
```

Install the tools once. `sudo` in this distro asks for a password; `wsl -u root` from PowerShell does not:

```bash
wsl -d Ubuntu-24.04 -u root
apt-get update
apt-get install -y qemu-system-x86 qemu-system-arm qemu-user-static busybox-static gcc-aarch64-linux-gnu
usermod -aG kvm andrii   # the name from `id` inside Ubuntu, not root
exit
```

Group `kvm` is visible only in a new WSL session. Check it before the lab:

```bash
wsl -d Ubuntu-24.04
id
ls -l /dev/kvm
```

`id` must list `kvm`. `/dev/kvm` is `crw-rw---- root:kvm`. `kvm_intel` nested should be `Y` (`cat /sys/module/kvm_intel/parameters/nested`).

Close standard input. In an interactive terminal, `qemu-system-* -serial stdio` takes the TTY, writes nothing into `out/*.log`, and sits until `timeout` kills it with exit 124. `</dev/null` keeps the serial console in the log file. The guest then reboots and QEMU exits by itself.

```bash
bash scripts/lab.sh < /dev/null
```

The script downloads the Alpine virt kernels on first run (or reuses `kernels/`), compiles `guest/hello.c` and `guest/init.c` for x86_64 and aarch64, and writes `out/`. Read `out/SUMMARY.md`. A good run prints `SUMMARY failed_checks=0`.

These exits are the cases that are supposed to fail:

| Run | Exit | Why it is still a pass |
| --- | --- | --- |
| 04 | 1 | user-mode QEMU rejects `-accel kvm` |
| 07 | 1 | `-cpu host` with TCG |
| 08 | 1 | aarch64 system binary has no KVM accelerator |
| 10 | 0 | wrong UART, empty log, guest still reboots |
| 11 | 124 | no kernel, `timeout` stops SeaBIOS |

Runs 01, 02, 03, 05, 06, and 09 exit 0 and their logs contain `hello arch=` or `LAB_BOOT_DONE`.

The same input redirect is required for the side-by-side run:

```bash
bash scripts/parallel.sh < /dev/null
```

Both `qemu-system-x86_64` (KVM) and `qemu-system-aarch64` (TCG) should exit 0. The record is `out/parallel/SUMMARY.md`.

If bash prints `$'\r': command not found` on `set -u`, the script was checked out with Windows line endings. `.gitattributes` forces `*.sh` to LF. Pull that file, then `git checkout -- scripts/*.sh`, or strip CR once with `sed -i 's/\r$//' scripts/*.sh`.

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

## Problems we hit, and what we did

| Problem | What we did |
| --- | --- |
| Windows had no `qemu-system-*` on `PATH`. `Win32_Processor.VirtualizationFirmwareEnabled` was false. | The stand runs in Ubuntu 24.04 under WSL2. This distro already had `/dev/kvm` and `kvm_intel` `nested=Y`. Those two checks are the ones that matter. |
| Opening `/dev/kvm` returned errno 13, `Permission denied`. The node is `crw-rw---- root:kvm`, and the login was not in group `kvm`. `sudo` asked for a password. | `wsl -u root` installed QEMU, BusyBox, and `gcc-aarch64-linux-gnu`, then ran `usermod -aG kvm`. The group is visible only in a new WSL session. `out/00-host.log` is from that session and shows `kvm_open=ok`. |
| The first system boots reached Alpine `7.3.7-1-virt` and panicked with `Failed to execute /init (error -2)` (ENOENT). One initramfs held a shell script plus the x86_64 `busybox-static`. The kernel tries `/init`, then `/bin/sh`. That interpreter was not a binary of the guest, so the x86 boot and the aarch64 boot died the same way. | `guest/init.c` is compiled static for each ISA. `lab.sh` writes `out/initrd-x86.cpio.gz` and `out/initrd-aarch64.cpio.gz`. The cpio is built under `/tmp`, because an archive of symlinks created on the Windows mount does not survive. |
| `qemu-x86_64-static -accel kvm` stops with `unknown option 'accel'`. | Left as run 04. User mode has no KVM switch, so that hello binary stays on TCG. |
| `-machine accel=tcg -cpu host` stops with `CPU model 'host' requires KVM or HVF`. | TCG boots use `-cpu qemu64` (run 05). `-cpu host` is used only with KVM (run 06). Run 07 keeps the failing pair so the error stays in the log. |
| `qemu-system-aarch64 -accel kvm` on this amd64 package stops with `invalid accelerator kvm`. | The aarch64 system guest uses `-machine virt,accel=tcg` (run 09). This package was built without a KVM accelerator, so there is no flag to turn on. |
| `console=ttyS0` on the virt machine exited 0 in about a second and left a 0-byte log. | The virt console is `ttyAMA0`. The `pc` console is `ttyS0`. Run 09 passes `ttyAMA0`. Run 10 still passes `ttyS0`, so the empty log remains a visible failure. `-no-reboot` still shuts QEMU down when the guest reboots on the UART nobody is reading. |
| `LAB_BOOT_OK` landed on the same line as a kernel message. Guest stdout and printk share the serial port. | `init.c` line-buffers stdout with `setvbuf(stdout, NULL, _IOLBF, 0)`, so the marker stays on its own line. |
| A hello loop of 8 million iterations was 0.015 s native and about 0.035 s under QEMU. The whole QEMU process was about 5.7 s with TCG and 5.0 s with KVM. Neither number showed the CPU gap. SeaBIOS and iPXE run before Linux. | `hello.c` now loops 100 million times. The comparison that shows TCG against KVM is `LOOP elapsed_ms` inside the guest: 69 ms against 7 ms on the first run, and 88 ms against 6 ms when both guests ran together. |
| The TCG kernel says `Booting paravirtualized kernel on bare hardware` and the CPU is `QEMU Virtual CPU version 2.5+`. | Read "bare hardware" as "not KVM". The KVM guest prints `Hypervisor detected: KVM` and the host model `13th Gen Intel(R) Core(TM) i7-13700H`. |

## Files

- `guest/hello.c` is the user-mode program, built twice (x86_64 and aarch64, static).
- `guest/init.c` is the system-mode `/init`, also built twice.
- `scripts/lab.sh` downloads kernels, builds `out/initrd-x86.cpio.gz` and `out/initrd-aarch64.cpio.gz`, and runs the cases.
- `scripts/parallel.sh` starts the x86 KVM guest, the aarch64 TCG guest, the native hello, and `qemu-aarch64-static` together.
- `kernels/` is the Alpine virt kernel cache.

## First run on this PC

Host: Ubuntu 24.04 in WSL2, nested VT-x, `/dev/kvm` opened after the user was added to group `kvm`.

Same hello loop, wall time: native x86_64 0.060 s, `qemu-x86_64-static` 0.230 s, `qemu-aarch64-static` 0.276 s.

Same guest loop inside the system VM: TCG `-cpu qemu64` reported `QEMU Virtual CPU version 2.5+` and `elapsed_ms=69`. KVM `-cpu host` reported `Hypervisor detected: KVM`, `13th Gen Intel(R) Core(TM) i7-13700H`, and `elapsed_ms=7`. The aarch64 TCG guest reported CPU implementer `0x41`, part `0xd03` (Cortex-A53), and `elapsed_ms=81`.

The whole x86 QEMU process took about 5.7 s with TCG and 5.0 s with KVM. That gap is small because SeaBIOS and Linux startup dominate it.

## Parallel run

`bash scripts/parallel.sh < /dev/null` starts four processes in the same Ubuntu 24.04 WSL2 distro. The raw record is `out/parallel/SUMMARY.md`.

On 2026-12-08 at 18:31:55 the four start times fell within 22 ms. A process listing 0.4 s later showed both system emulators still alive:

- `qemu-system-x86_64 -machine accel=kvm,type=pc -cpu host`
- `qemu-system-aarch64 -machine virt,accel=tcg -cpu cortex-a53`

Both guests printed `LAB_BOOT_DONE` and the QEMU processes exited together at 18:32:00.

| Process | Result |
| --- | --- |
| x86 guest, KVM | `Hypervisor detected: KVM`, model `13th Gen Intel(R) Core(TM) i7-13700H`, in-guest loop 6 ms |
| aarch64 guest, TCG | `aarch64`, CPU part `0xd03` (Cortex-A53), in-guest loop 88 ms |
| native `hello` | `arch=x86_64`, exit 0 |
| `qemu-aarch64-static hello` | `arch=aarch64`, exit 0 |

The two hello programs exited in about 0.4 s, while the system guests were still booting. For that overlap all four processes existed in the one distro. The aarch64 TCG loop was more than ten times the KVM loop (88 ms against 6 ms). That ratio is not a measurement of real ARM hardware.
