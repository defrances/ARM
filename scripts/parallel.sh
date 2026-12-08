#!/bin/bash
# Run an x86_64 KVM guest and an aarch64 TCG guest at the same time,
# plus one native x86 binary and one qemu-aarch64-static binary.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KERNELS="$ROOT/kernels"
PAR="$ROOT/out/parallel"
mkdir -p "$PAR"

stamp() { date +%Y-%m-%dT%H:%M:%S.%N; }

build_initrd() {
    local cc="$1"
    local image="$2"
    local work
    work="$(mktemp -d)"
    mkdir -p "$work/proc" "$work/sys" "$work/dev"
    "$cc" -static -O2 -Wall -o "$work/init" "$ROOT/guest/init.c"
    chmod 755 "$work/init"
    (
        cd "$work"
        find . -print0 | busybox cpio --null -o -H newc
    ) | gzip -9 >"$image"
    rm -rf "$work"
}

gcc -static -O2 -Wall -o "$PAR/hello-x86_64" "$ROOT/guest/hello.c"
aarch64-linux-gnu-gcc -static -O2 -Wall -o "$PAR/hello-aarch64" "$ROOT/guest/hello.c"
build_initrd gcc "$PAR/initrd-x86.cpio.gz"
build_initrd aarch64-linux-gnu-gcc "$PAR/initrd-aarch64.cpio.gz"

{
    echo "host_start=$(stamp)"
    echo "id=$(id)"
    echo "uname=$(uname -m) $(uname -r)"
} >"$PAR/host.log"

run_x86() {
    timeout -k 5 60 qemu-system-x86_64 \
        -m 256 -smp 1 \
        -kernel "$KERNELS/vmlinuz-x86_64" \
        -initrd "$PAR/initrd-x86.cpio.gz" \
        -append "console=ttyS0 rdinit=/init panic=1" \
        -display none -nographic -monitor none -serial stdio -no-reboot \
        -machine accel=kvm,type=pc \
        -cpu host
}

run_arm() {
    timeout -k 5 60 qemu-system-aarch64 \
        -m 256 -smp 1 \
        -kernel "$KERNELS/vmlinuz-aarch64" \
        -initrd "$PAR/initrd-aarch64.cpio.gz" \
        -append "console=ttyAMA0 rdinit=/init panic=1" \
        -display none -nographic -monitor none -serial stdio -no-reboot \
        -machine virt,accel=tcg \
        -cpu cortex-a53
}

echo "launch=$(stamp)" | tee "$PAR/timeline.log"

run_x86 >"$PAR/x86-kvm.log" 2>"$PAR/x86-kvm.err" &
x86_pid=$!
echo "x86_pid=$x86_pid start=$(stamp)" | tee -a "$PAR/timeline.log"

run_arm >"$PAR/arm-tcg.log" 2>"$PAR/arm-tcg.err" &
arm_pid=$!
echo "arm_pid=$arm_pid start=$(stamp)" | tee -a "$PAR/timeline.log"

"$PAR/hello-x86_64" >"$PAR/user-native-x86.log" 2>&1 &
native_pid=$!
echo "native_pid=$native_pid start=$(stamp)" | tee -a "$PAR/timeline.log"

qemu-aarch64-static "$PAR/hello-aarch64" >"$PAR/user-aarch64.log" 2>&1 &
user_arm_pid=$!
echo "user_arm_pid=$user_arm_pid start=$(stamp)" | tee -a "$PAR/timeline.log"

sleep 0.4
{
    echo "sample=$(stamp)"
    ps -eo pid,ppid,etime,pcpu,pmem,args | grep -E 'qemu-system|qemu-aarch64-static|hello-x86_64|hello-aarch64' | grep -v grep
} >"$PAR/ps-while-both.log" 2>&1

wait "$native_pid"
echo "native_exit=$? end=$(stamp)" | tee -a "$PAR/timeline.log"
wait "$user_arm_pid"
echo "user_arm_exit=$? end=$(stamp)" | tee -a "$PAR/timeline.log"
wait "$x86_pid"
echo "x86_exit=$? end=$(stamp)" | tee -a "$PAR/timeline.log"
wait "$arm_pid"
echo "arm_exit=$? end=$(stamp)" | tee -a "$PAR/timeline.log"

python3 - "$PAR" <<'PY'
import pathlib, sys
par = pathlib.Path(sys.argv[1])

def text(name):
    path = par / name
    return path.read_text(errors="replace") if path.exists() else ""

def marker(name):
    body = text(name)
    lines = [ln for ln in body.splitlines() if any(token in ln for token in (
        "LAB_BOOT_OK", "LAB_BOOT_DONE", "UNAME", "LOOP", "model name",
        "Hypervisor detected", "CPU part", "hello arch="))]
    return lines

parts = ["# Parallel run", "", "Timeline:", "```", text("timeline.log").rstrip(), "```", ""]
parts += ["Processes alive together after launch:", "```", text("ps-while-both.log").rstrip(), "```", ""]
for name in ("x86-kvm.log", "arm-tcg.log", "user-native-x86.log", "user-aarch64.log"):
    parts += [f"## {name}", "```", *marker(name), "```", ""]
    err = text(name.replace(".log", ".err")) if name.endswith("-kvm.log") or name.endswith("-tcg.log") else ""
    if err.strip():
        parts += [f"stderr {name}:", "```", err.rstrip(), "```", ""]
(par / "SUMMARY.md").write_text("\n".join(parts) + "\n", encoding="utf-8")
print((par / "SUMMARY.md").read_text(encoding="utf-8"))
PY
