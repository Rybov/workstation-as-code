#!/usr/bin/env bash
# QEMU/KVM test VM for the playbook. Usage: vm/vm.sh {install|boot|reset|serve}
#   install  boot the Arch ISO on a blank disk; run archinstall by hand
#   boot     boot the installed system on a throwaway overlay (base disk stays clean)
#   reset    discard the overlay (back to the fresh archinstall state)
#   serve    serve the repo tarball on :8000 so the VM can fetch it
set -euo pipefail

cd "$(dirname "$0")"
DIR="${VM_DIR:-$HOME/.local/share/workstation-vm}"
ISO="$DIR/archlinux-x86_64.iso"
BASE="$DIR/base.qcow2"
OVERLAY="$DIR/overlay.qcow2"
OVMF_CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd
OVMF_VARS_TEMPLATE=/usr/share/edk2/x64/OVMF_VARS.4m.fd
mkdir -p "$DIR"

qemu_common=(
  qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 6G
  -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE"
  -drive if=pflash,format=raw,file="$DIR/OVMF_VARS.fd"
  -device virtio-vga-gl -display gtk,gl=on
  -device virtio-net-pci,netdev=n0 -netdev user,id=n0
  -device qemu-xhci -device usb-tablet
)

# Verify the ISO's PGP signature against the Arch keyring installed on the host
# (package archlinux-keyring). A checksum from the same mirror proves integrity only.
verify_iso() {
  local gh; gh=$(mktemp -d); chmod 700 "$gh"
  GNUPGHOME=$gh gpg --dearmor < /usr/share/pacman/keyrings/archlinux.gpg > "$gh/keyring.gpg" 2>/dev/null
  GNUPGHOME=$gh gpgv --keyring "$gh/keyring.gpg" "$ISO.sig" "$ISO"
  local rc=$?
  rm -rf "$gh"
  return $rc
}

case "${1:-}" in
  install)
    if [[ ! -f $ISO ]]; then
      echo "Downloading Arch ISO..."
      curl -L --fail -o "$ISO" https://geo.mirror.pkgbuild.com/iso/latest/archlinux-x86_64.iso
      curl -L --fail -o "$ISO.sig" https://geo.mirror.pkgbuild.com/iso/latest/archlinux-x86_64.iso.sig
    fi
    verify_iso || { echo "ISO signature check FAILED, removing download." >&2; rm -f "$ISO" "$ISO.sig"; exit 1; }
    [[ -f $BASE ]] || qemu-img create -f qcow2 "$BASE" 60G
    cp "$OVMF_VARS_TEMPLATE" "$DIR/OVMF_VARS.fd"
    exec "${qemu_common[@]}" -drive file="$BASE",if=virtio -cdrom "$ISO" -boot d
    ;;
  boot)
    [[ -f $OVERLAY ]] || qemu-img create -f qcow2 -b "$BASE" -F qcow2 "$OVERLAY"
    exec "${qemu_common[@]}" -drive file="$OVERLAY",if=virtio
    ;;
  reset)
    rm -f "$OVERLAY"; echo "Overlay removed."
    ;;
  serve)
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    tar -czf "$tmp/repo.tar.gz" -C .. --exclude=.git --exclude=vm ansible
    echo "Serving on :8000 (VM sees host as 10.0.2.2). Ctrl-C to stop."
    cd "$tmp" && python -m http.server 8000 --bind 127.0.0.1
    ;;
  *) sed -n '2,6p' "$0"; exit 1 ;;
esac
