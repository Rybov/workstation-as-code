# VM

A QEMU/KVM test VM for the playbook. The tasks live in [Taskfile.yml](Taskfile.yml) and are included by the root Taskfile, so you run them
as `./taskw vm:<name>` from the repo root. Every task is safe to run again.

Host needs `qemu-desktop`, `edk2-ovmf`, `archlinux-keyring` (verifies the ISO's PGP signature), `python`, `curl` and `gnupg`.
Install them once with `./taskw vm:setup` (asks for sudo). KVM must be available (`/dev/kvm`).

## Workflow

1. `./taskw vm:setup` (once), then `./taskw vm:install`: downloads the Arch ISO, checks its signature and boots it. Run `archinstall`
   with the settings from [archinstall-notes.md](archinstall-notes.md), then power off.
2. `./taskw vm:boot`: boots the installed system on a throwaway overlay. The base disk stays untouched.
3. In the VM, get the repo and apply it. Bare-metal roles are skipped with `physical_machine=false`:
   ```bash
   git clone https://github.com/Rybov/workstation-as-code.git && cd workstation-as-code
   ./taskw setup
   ./taskw apply -- -e physical_machine=false
   ```
   Run `apply` a second time to check idempotence (it should report `changed=0`).
4. `./taskw vm:reset` undoes everything since `archinstall` (the installed system stays), so you can retest quickly.
5. `./taskw vm:delete` removes the VM completely, including the installed system, so `archinstall` has to be
   done again (asks first; the downloaded ISO is kept).

## Testing unpushed changes

Run `./taskw vm:serve` on the host (serves only the `ansible/` directory on `127.0.0.1:8000`) and in
the VM:

```bash
curl -sL http://10.0.2.2:8000/repo.tar.gz | tar xz && cd ansible
```

The tarball also contains your git-ignored `local.yml` and generated `monitors.lua`.

## Notes

- Do not use `check` on a fresh VM: dry runs do not install packages, so service units are missing
  (see the Ansible README). Use `apply`.
- Shortcuts with `Super` are handled by the host's Hyprland first. Click into the VM window and press
  `Ctrl+Alt+G` to grab the keyboard, or type commands in a terminal inside the VM.
- Set `VM_DIR=/some/path` to keep the VM files somewhere other than `~/.local/share/workstation-vm`.
- The VM has no access to host files; Steam shows your account's library but installs nothing from the host.
