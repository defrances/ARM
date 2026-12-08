# Lab results

- ok 01-user-native-x86: same binary, CPU runs it directly. elapsed_sec=0.060
- ok 02-user-qemu-x86-tcg: qemu-x86_64 user mode still translates via TCG. There is no -accel kvm here. elapsed_sec=0.230
- ok 03-user-qemu-aarch64-tcg: one aarch64 ELF, syscalls translated to the x86 host kernel. This is the pipeline shape. elapsed_sec=0.276
- ok 04-user-accel-flag-rejected: user-mode QEMU has no KVM switch.
- ok 05-system-x86-tcg: full PC: kernel + initramfs, software CPU (TCG), -cpu qemu64.
- ok 06-system-x86-kvm-cpu-host: same guest on the real CPU through /dev/kvm. -cpu host. elapsed_sec=5.007
- ok 07-system-x86-tcg-cpu-host: expected failure: -cpu host belongs to KVM, not to TCG.
- ok 08-system-aarch64-kvm: expected failure: this host is x86_64, so an aarch64 system VM cannot use KVM.
- ok 09-system-aarch64-tcg: aarch64 system VM on x86 only through TCG. Slow, and not a device timing result.
- ok 10-system-aarch64-wrong-console: expected silent serial: virt console is ttyAMA0. ttyS0 leaves the log empty while the guest still reboots.
- ok 11-system-x86-no-kernel: firmware starts, there is no kernel, the lab marker never appears.

Host:
```
id=uid=1000(andrii) gid=1000(andrii) groups=1000(andrii),4(adm),24(cdrom),27(sudo),30(dip),46(plugdev),100(users),993(kvm),1001(docker)
kvm_device=crw-rw---- 1 root kvm 10, 232 Dec  8 18:14 /dev/kvm
kvm_open=ok
nested=Y
```

Guest CPU lines:
## 05-system-x86-tcg
```
[    0.031588] Booting paravirtualized kernel on bare hardware
[    1.748902] smpboot: CPU0: AMD QEMU Virtual CPU version 2.5+ (family: 0xf, model: 0x6b, stepping: 0x1)
LAB_BOOT_OK
UNAME Linux 7.3.7-1-virt #2-Alpine SMP PREEMPT_DYNAMIC 2026-12-02 11:22:33 x86_64
model name	: QEMU Virtual CPU version 2.5+
LOOP checksum=542894464 elapsed_ms=69
LAB_BOOT_DONE
```
## 06-system-x86-kvm-cpu-host
```
[    0.000000] Hypervisor detected: KVM
[    0.006604] Booting paravirtualized kernel on KVM
[    1.711052] smpboot: CPU0: 13th Gen Intel(R) Core(TM) i7-13700H (family: 0x6, model: 0xba, stepping: 0x2)
LAB_BOOT_OK[    2.853199] Write protecting the kernel read-only data: 28672k
UNAME Linux 7.3.7-1-virt #2-Alpine SMP PREEMPT_DYNAMIC 2026-12-02 11:22:33 x86_64[    2.864639] Run /init as init process
model name	: 13th Gen Intel(R) Core(TM) i7-13700H
LOOP checksum=542894464 elapsed_ms=7
LAB_BOOT_DONE
```
## 09-system-aarch64-tcg
```
LAB_BOOT_OK
UNAME Linux 7.3.7-1-virt #2-Alpine SMP PREEMPT_DYNAMIC 2026-12-02 11:22:33 aarch64
Features	: fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid
CPU implementer	: 0x41
CPU part	: 0xd03
LOOP checksum=542894464 elapsed_ms=81
LAB_BOOT_DONE
```
