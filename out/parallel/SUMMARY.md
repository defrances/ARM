# Parallel run

Timeline:
```
launch=2026-12-08T18:31:55.740762671
x86_pid=521 start=2026-12-08T18:31:55.745046417
arm_pid=525 start=2026-12-08T18:31:55.748327188
native_pid=532 start=2026-12-08T18:31:55.757391041
user_arm_pid=539 start=2026-12-08T18:31:55.762192710
native_exit=0 end=2026-12-08T18:31:56.175437879
user_arm_exit=0 end=2026-12-08T18:31:56.178511084
x86_exit=0 end=2026-12-08T18:32:00.502575126
arm_exit=0 end=2026-12-08T18:32:00.506709271
```

Processes alive together after launch:
```
sample=2026-12-08T18:31:56.169334253
    526     521       00:00  0.0  0.0 timeout -k 5 60 qemu-system-x86_64 -m 256 -smp 1 -kernel /mnt/d/Andrey/ARM/kernels/vmlinuz-x86_64 -initrd /mnt/d/Andrey/ARM/out/parallel/initrd-x86.cpio.gz -append console=ttyS0 rdinit=/init panic=1 -display none -nographic -monitor none -serial stdio -no-reboot -machine accel=kvm,type=pc -cpu host
    529     526       00:00 67.4  0.9 qemu-system-x86_64 -m 256 -smp 1 -kernel /mnt/d/Andrey/ARM/kernels/vmlinuz-x86_64 -initrd /mnt/d/Andrey/ARM/out/parallel/initrd-x86.cpio.gz -append console=ttyS0 rdinit=/init panic=1 -display none -nographic -monitor none -serial stdio -no-reboot -machine accel=kvm,type=pc -cpu host
    531     525       00:00  0.0  0.0 timeout -k 5 60 qemu-system-aarch64 -m 256 -smp 1 -kernel /mnt/d/Andrey/ARM/kernels/vmlinuz-aarch64 -initrd /mnt/d/Andrey/ARM/out/parallel/initrd-aarch64.cpio.gz -append console=ttyAMA0 rdinit=/init panic=1 -display none -nographic -monitor none -serial stdio -no-reboot -machine virt,accel=tcg -cpu cortex-a53
    533     531       00:00 83.3  1.0 qemu-system-aarch64 -m 256 -smp 1 -kernel /mnt/d/Andrey/ARM/kernels/vmlinuz-aarch64 -initrd /mnt/d/Andrey/ARM/out/parallel/initrd-aarch64.cpio.gz -append console=ttyAMA0 rdinit=/init panic=1 -display none -nographic -monitor none -serial stdio -no-reboot -machine virt,accel=tcg -cpu cortex-a53
```

## x86-kvm.log
```
[    0.000000] Hypervisor detected: KVM
LAB_BOOT_OK[    2.614827] Freeing unused kernel image (text/rodata gap) memory: 972K
UNAME Linux 7.3.7-1-virt #2-Alpine SMP PREEMPT_DYNAMIC 2026-12-02 11:22:33 x86_64
model name	: 13th Gen Intel(R) Core(TM) i7-13700H
LOOP checksum=542894464 elapsed_ms=6
LAB_BOOT_DONE
```

## arm-tcg.log
```
LAB_BOOT_OK
UNAME Linux 7.3.7-1-virt #2-Alpine SMP PREEMPT_DYNAMIC 2026-12-02 11:22:33 aarch64
CPU part	: 0xd03
LOOP checksum=542894464 elapsed_ms=88
LAB_BOOT_DONE
```

## user-native-x86.log
```
hello arch=x86_64 pid=532 checksum=887459712
```

## user-aarch64.log
```
hello arch=aarch64 pid=539 checksum=887459712
```

