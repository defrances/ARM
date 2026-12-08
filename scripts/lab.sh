#!/bin/bash
# Learning lab: QEMU user mode, TCG system emulation, and KVM.
# Runs on the x86_64 Ubuntu WSL distro. Does not need an interactive sudo password
# after qemu-system-x86, qemu-system-arm, qemu-user-static, busybox-static,
# and gcc-aarch64-linux-gnu are installed and the user is in group kvm.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/out"
KERNELS="$ROOT/kernels"
mkdir -p "$OUT" "$KERNELS"

log() { printf '%s\n' "$*"; }

timed() {
    local name="$1"
    shift
    local logfile="$OUT/$name.log"
    local timefile="$OUT/$name.time"
    log "RUN $name"
    TIMEFORMAT='elapsed_sec=%R'
    {
        time "$@" >"$logfile" 2>&1
    } 2>"$timefile"
    local status=$?
    echo "$status" >"$OUT/$name.exit"
    log "  exit=$status elapsed=$(cat "$timefile")"
    return 0
}

fetch_kernel() {
    local url="$1"
    local dest="$2"
    if [ -s "$dest" ]; then
        log "kernel cached: $dest"
        return 0
    fi
    log "download $url"
    curl -fL --retry 3 --retry-delay 2 -o "$dest.partial" "$url"
    mv "$dest.partial" "$dest"
}

build_hello() {
    log "compile hello"
    gcc -static -O2 -Wall -o "$OUT/hello-x86_64" "$ROOT/guest/hello.c"
    aarch64-linux-gnu-gcc -static -O2 -Wall -o "$OUT/hello-aarch64" "$ROOT/guest/hello.c"
    file "$OUT/hello-x86_64" "$OUT/hello-aarch64" >"$OUT/00-file.log"
}

build_initrd() {
    local cc="$1"
    local init_bin="$2"
    local image="$3"
    local work
    work="$(mktemp -d)"
    mkdir -p "$work/proc" "$work/sys" "$work/dev"
    "$cc" -static -O2 -Wall -o "$work/init" "$ROOT/guest/init.c"
    chmod 755 "$work/init"
    cp "$work/init" "$init_bin"
    # Archive on ext4. The kernel looks up "init" at the root of the newc archive.
    (
        cd "$work"
        find . -print0 | busybox cpio --null -o -H newc
    ) | gzip -9 >"$image"
    rm -rf "$work"
    log "initrd $image $(wc -c <"$image") bytes"
}

boot_x86() {
    local accel="$1"
    local cpu="$2"
    shift 2
    timeout -k 5 45 qemu-system-x86_64 \
        -m 256 -smp 1 \
        -kernel "$KERNELS/vmlinuz-x86_64" \
        -initrd "$OUT/initrd-x86.cpio.gz" \
        -append "console=ttyS0 rdinit=/init panic=1" \
        -display none -nographic -monitor none -serial stdio -no-reboot \
        -machine "accel=${accel},type=pc" \
        -cpu "$cpu" \
        "$@"
}

boot_arm() {
    local accel="$1"
    local console="$2"
    timeout -k 5 "${3:-45}" qemu-system-aarch64 \
        -m 256 -smp 1 \
        -kernel "$KERNELS/vmlinuz-aarch64" \
        -initrd "$OUT/initrd-aarch64.cpio.gz" \
        -append "console=${console} rdinit=/init panic=1" \
        -display none -nographic -monitor none -serial stdio -no-reboot \
        -machine "virt,accel=${accel}" \
        -cpu cortex-a53
}

fetch_kernel "https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/x86_64/netboot/vmlinuz-virt" \
    "$KERNELS/vmlinuz-x86_64"
fetch_kernel "https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/aarch64/netboot/vmlinuz-virt" \
    "$KERNELS/vmlinuz-aarch64"
build_hello
build_initrd gcc "$OUT/init-x86_64" "$OUT/initrd-x86.cpio.gz"
build_initrd aarch64-linux-gnu-gcc "$OUT/init-aarch64" "$OUT/initrd-aarch64.cpio.gz"

{
    echo "id=$(id)"
    echo "kvm_device=$(ls -l /dev/kvm 2>&1)"
    python3 - <<'PY'
import os
try:
    fd = os.open("/dev/kvm", os.O_RDWR)
    os.close(fd)
    print("kvm_open=ok")
except OSError as exc:
    print(f"kvm_open=fail errno={exc.errno} {exc.strerror}")
PY
    echo "nested=$(cat /sys/module/kvm_intel/parameters/nested 2>/dev/null || echo n/a)"
} >"$OUT/00-host.log"

timed 01-user-native-x86 "$OUT/hello-x86_64"
timed 02-user-qemu-x86-tcg qemu-x86_64-static "$OUT/hello-x86_64"
timed 03-user-qemu-aarch64-tcg qemu-aarch64-static "$OUT/hello-aarch64"
timed 04-user-accel-flag-rejected qemu-x86_64-static -accel kvm "$OUT/hello-x86_64"
timed 05-system-x86-tcg boot_x86 tcg qemu64
timed 06-system-x86-kvm-cpu-host boot_x86 kvm host
timed 07-system-x86-tcg-cpu-host boot_x86 tcg host
timed 08-system-aarch64-kvm boot_arm kvm ttyAMA0 15
timed 09-system-aarch64-tcg boot_arm tcg ttyAMA0 60
timed 10-system-aarch64-wrong-console boot_arm tcg ttyS0 12
timed 11-system-x86-no-kernel timeout -k 5 8 qemu-system-x86_64 \
    -m 128 -display none -nographic -monitor none -serial stdio -no-reboot \
    -machine accel=tcg,type=pc

python3 - "$OUT" <<'PY'
import pathlib, sys
out = pathlib.Path(sys.argv[1])

def text(name):
    path = out / name
    return path.read_text(errors="replace") if path.exists() else ""

def has(name, needle):
    return needle in text(name + ".log")

def elapsed(name):
    raw = text(name + ".time").strip()
    return raw or "n/a"

rows = []

def add(name, verdict, why):
    rows.append((name, verdict, why))

add("01-user-native-x86", "ok" if has("01-user-native-x86", "arch=x86_64") else "FAIL",
    "same binary, CPU runs it directly. " + elapsed("01-user-native-x86"))
add("02-user-qemu-x86-tcg", "ok" if has("02-user-qemu-x86-tcg", "arch=x86_64") else "FAIL",
    "qemu-x86_64 user mode still translates via TCG. There is no -accel kvm here. " + elapsed("02-user-qemu-x86-tcg"))
add("03-user-qemu-aarch64-tcg", "ok" if has("03-user-qemu-aarch64-tcg", "arch=aarch64") else "FAIL",
    "one aarch64 ELF, syscalls translated to the x86 host kernel. This is the pipeline shape. " + elapsed("03-user-qemu-aarch64-tcg"))
add("04-user-accel-flag-rejected", "ok" if "option" in text("04-user-accel-flag-rejected.log").lower() or text("04-user-accel-flag-rejected.exit").strip() not in ("", "0") else "CHECK",
    "user-mode QEMU has no KVM switch.")
add("05-system-x86-tcg", "ok" if has("05-system-x86-tcg", "LAB_BOOT_DONE") else "FAIL",
    "full PC: kernel + initramfs, software CPU (TCG), -cpu qemu64.")
add("06-system-x86-kvm-cpu-host", "ok" if has("06-system-x86-kvm-cpu-host", "LAB_BOOT_DONE") else "FAIL",
    "same guest on the real CPU through /dev/kvm. -cpu host. " + elapsed("06-system-x86-kvm-cpu-host"))
add("07-system-x86-tcg-cpu-host", "ok" if not has("07-system-x86-tcg-cpu-host", "LAB_BOOT_DONE") else "FAIL",
    "expected failure: -cpu host belongs to KVM, not to TCG.")
add("08-system-aarch64-kvm", "ok" if not has("08-system-aarch64-kvm", "LAB_BOOT_DONE") else "FAIL",
    "expected failure: this host is x86_64, so an aarch64 system VM cannot use KVM.")
add("09-system-aarch64-tcg", "ok" if has("09-system-aarch64-tcg", "LAB_BOOT_DONE") else "FAIL",
    "aarch64 system VM on x86 only through TCG. Slow, and not a device timing result.")
add("10-system-aarch64-wrong-console", "ok" if not has("10-system-aarch64-wrong-console", "LAB_BOOT_OK") else "FAIL",
    "expected silent serial: virt console is ttyAMA0. ttyS0 leaves the log empty while the guest still reboots.")
add("11-system-x86-no-kernel", "ok" if not has("11-system-x86-no-kernel", "LAB_BOOT_OK") else "FAIL",
    "firmware starts, there is no kernel, the lab marker never appears.")

lines = ["# Lab results", ""]
failed = 0
for name, verdict, why in rows:
    if verdict != "ok":
        failed += 1
    lines.append(f"- {verdict} {name}: {why}")
lines.append("")
lines.append("Host:")
lines.append("```")
lines.append(text("00-host.log").rstrip())
lines.append("```")
lines.append("")
lines.append("Guest CPU lines:")
for name in ("05-system-x86-tcg", "06-system-x86-kvm-cpu-host", "09-system-aarch64-tcg"):
    body = text(name + ".log")
    picked = [ln for ln in body.splitlines() if any(token in ln for token in (
        "LAB_", "UNAME", "model name", "CPU implementer", "CPU part", "Features",
        "Hypervisor", "LOOP", "QEMU Virtual CPU", "Booting paravirtualized",
        "13th Gen"))]
    lines.append(f"## {name}")
    lines.append("```")
    lines.extend(picked[:12] or ["(no marker)"])
    lines.append("```")
(out / "SUMMARY.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
print(f"SUMMARY failed_checks={failed}")
for line in lines:
    if line.startswith("- "):
        print(line)
PY
