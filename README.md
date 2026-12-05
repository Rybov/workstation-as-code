# workstation-as-code

My Arch Linux + Hyprland workstation, described in Ansible.
The base system is installed with `archinstall`; this repo configures everything on top.

## Layout

One role per domain. Role directories are prefixed with their apply order; variables and tags use the plain name (`--tags desktop`). Inside a role, packages are split into named groups
(e.g. `desktop_packages.fonts`), so the purpose of each package stays documented.

```
ansible/
├── site.yml                  # the only place that lists and orders roles
├── group_vars/all/           # main.yml (shared), local.yml (git-ignored, personal)
└── roles/<NN>_<name>/        # NN = apply order (steps of 5, leaves room to insert)
    ├── defaults/main.yml     # <name>_packages (groups), _system_services, _user_services, _links
    ├── tasks/                # main.yml imports packages.yml, services.yml, config.yml
    └── files/                # config symlinked into $HOME (only if the role has any)
vm/                           # QEMU test VM helper
```

| Role | Contents |
|---|---|
| `10_base` | core system, basic tools, time sync |
| `15_hardware` | CPU microcode, NVIDIA, bootloader, disk health, bluetooth, solaar (bare metal only) |
| `20_storage` | btrfs, LVM, snapper, zram (bare metal only) |
| `25_network` | NetworkManager, Wi-Fi, firewall |
| `30_audio` | PipeWire and codecs |
| `35_desktop` | Hyprland, waybar, rofi, terminal, files, fonts, keyring |
| `40_shell` | `.bashrc`, command-line utilities |
| `45_dev` | git, docker, VS Code, cloud CLIs, language managers |
| `50_apps` | browser, chat, office, media |
| `55_gaming` | Steam, Lutris, Wine |

Compare with the system using `pacman -Qqen`.
Roles tagged `hardware` are skipped when `physical_machine=false`.
No secrets (`.ssh`, `.gnupg`, tokens) belong in this repo.

## Personal settings

Git identity and monitor descriptions are not committed. Copy the example and fill it in:

```bash
cp ansible/group_vars/all/local.yml.example ansible/group_vars/all/local.yml
```

`local.yml` and the generated `roles/35_desktop/files/hypr/monitors.lua` are git-ignored.
Without them the playbook still runs: git identity is skipped and monitors are auto-placed.

## Apply on a real machine

After a fresh `archinstall` (with `git`), clone and run via the wrapper. It uses `task`
from PATH or downloads a pinned, checksum-verified go-task:

```bash
git clone https://github.com/Rybov/workstation-as-code.git
cd workstation-as-code
./taskw setup                   # installs ansible, collections
./taskw check                     # preview (--check --diff)
./taskw apply                     # apply
./taskw apply -- --tags desktop   # a single role
./taskw                           # list tasks
```

Without the wrapper (plain Ansible):

```bash
cd ansible
ansible-galaxy collection install -r requirements.yml
ansible-playbook site.yml --check --diff --ask-become-pass
ansible-playbook site.yml --ask-become-pass
ansible-playbook site.yml --skip-tags hardware   # everything except bare-metal roles
```

## Test in a VM

Host needs: `sudo pacman -S qemu-desktop edk2-ovmf archlinux-keyring` (the latter verifies the ISO signature).

1. `vm/vm.sh install`: downloads the Arch ISO and boots it. Run `archinstall`
   (settings in `vm/archinstall-notes.md`), then power off.
2. `vm/vm.sh boot`: boots the installed system on a throwaway overlay. Base disk stays untouched.
3. In the VM, get the repo and run it. Bare-metal roles (tagged `hardware`) are skipped with `physical_machine=false`:
   ```bash
   git clone https://github.com/Rybov/workstation-as-code.git && cd workstation-as-code
   ./taskw setup
   ./taskw check -- -e physical_machine=false
   ./taskw apply -- -e physical_machine=false
   ```
   To test changes that are not pushed yet, run `vm/vm.sh serve` on the host and in the VM use
   `curl -sL http://10.0.2.2:8000/repo.tar.gz | tar xz && cd ansible`.
   Note that tarball also contains your git-ignored `local.yml`.
4. `vm/vm.sh reset` throws the overlay away to retest from a fresh install.
   Run `apply` twice to check idempotence (second run should report `changed=0`).
