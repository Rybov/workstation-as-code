# Ansible

The playbook that configures the machine after `archinstall`. Run it with `./taskw` from the
repo root (see the root README), or with plain Ansible as shown below.

## Layout

One role per domain. Role directories are prefixed with their apply order; variables and tags
use the plain name (`--tags desktop`). Inside a role, packages are split into named groups
(e.g. `desktop_packages.fonts`), so the purpose of each package stays documented.

```
ansible/
├── site.yml                  # the only place that lists and orders roles
├── tasks/deploy.yml          # copy config into $HOME (roles with files/)
├── tasks/deploy_system.yml   # copy system files into /etc (root-owned)
├── cleanup-backups.yml       # list / delete backups left by deploy (./taskw backups[-clean])
├── group_vars/all/           # main.yml (shared), local.yml (git-ignored, personal)
└── roles/<NN>_<name>/        # NN = apply order (steps of 5, leaves room to insert)
    ├── defaults/main.yml     # <name>_packages (groups), _system_services, _user_services, _files
    ├── tasks/                # main.yml imports packages.yml, config.yml, services.yml
    ├── files/                # static config copied into $HOME (only if the role has any)
    └── templates/            # config rendered from variables (palette, fonts, keyboard layout, ...)
```

| Role | Contents |
|---|---|
| `10_base` | core system, basic tools, time sync, pacman tuning, timezone and locale |
| `15_hardware` | CPU microcode, NVIDIA, bootloader + pacman hook, Wi-Fi modprobe fix, disk health, bluetooth, solaar (bare metal only) |
| `20_storage` | btrfs, LVM, snapper + snap-pac (root only: timeline snapshots and pre/post snapshots around updates), zram swap config (bare metal only) |
| `25_network` | NetworkManager, Wi-Fi, firewall |
| `30_audio` | PipeWire and codecs |
| `35_desktop` | Hyprland, waybar, rofi, terminal, files, fonts, keyring |
| `40_shell` | zsh (Starship prompt, autosuggestions, syntax highlighting, lazy-loaded nvm/SDKMAN), default login shell, command-line utilities |
| `45_dev` | git, docker, VS Code, cloud CLIs, language managers |
| `50_apps` | browser, chat, office, media |
| `55_gaming` | Steam, Lutris, Wine |

Roles tagged `hardware` (`15_hardware`, `20_storage`) are skipped when `physical_machine=false`.
The roles are a baseline, not a mirror of one machine. `./taskw drift` (read-only) lists baseline packages
that are missing on this machine, i.e. stale entries; `./taskw drift -- -e drift_extras=true` also lists
your own extras.

## Personal settings

Git identity and monitor descriptions are not committed. Copy the example and fill it in:

```bash
cp ansible/group_vars/all/local.yml.example ansible/group_vars/all/local.yml
```

`local.yml` and the generated `roles/35_desktop/files/hypr/monitors.lua` are git-ignored.
Without them the playbook still runs: git identity is skipped and monitors are auto-placed.
System defaults (timezone, locale, keymap, mirror countries) live in `roles/10_base/defaults/main.yml`
and can be overridden in `local.yml`. No secrets (`.ssh`, `.gnupg`, tokens) belong in this repo.

## Variables instead of hardcoded values

Everything that differs between people or machines is a variable with a default in the role's
`defaults/main.yml`; override it in `group_vars/all/local.yml` (see `local.yml.example` for all of them).

| Area | Variables |
|---|---|
| Account | `user`, `home` (default: the user running the playbook; the playbook refuses to run as root) |
| System | `base_hostname`, `base_timezone`, `base_locale`, `base_console_keymap`, `base_mirror_countries` |
| Hardware | `hardware_cpu_vendor`, `hardware_gpu_vendors` (both `auto`-detected), `hardware_esp_path`, `hardware_solaar_enabled`, `storage_zram_*` |
| Desktop | `desktop_kb_layout`, `desktop_terminal`, `desktop_file_manager`, `desktop_browser`, `desktop_calendar_url`, `desktop_lock_timeout`, fonts |
| Theme | `desktop_theme` (palette + corner radii) feeds waybar, swaync, swayosd, rofi, kitty and Hyprland rounding |

Files that use these variables are Jinja templates in `roles/<role>/templates/` and are rendered into
`$HOME` (or `/etc`) by `apply`; plain files stay in `files/`. Edit the template, not the rendered file.
Not variables on purpose: the Limine config and LVM/btrfs layout from archinstall (see `vm/archinstall-notes.md`).

## Snapshots: what exists and how to use them

Only the root subvolume `@` (`/`) is snapshotted, by snapper (config `root`, `snapper -c root ...`). `/home`, `/var/log`, the pacman cache and the data directories in `storage_subvolumes` are separate subvolumes and are not included. Snapshots live in `/.snapshots/<N>/snapshot`.

Where they come from:
- **pre/post pairs** around every pacman transaction (snap-pac). The `pre` snapshot of the bad update is the one to go back to.
- **timeline** snapshots (hourly, daily, monthly, yearly) with snapper's default limits. Old ones are removed by `snapper-cleanup.timer`.

The kernel lives on the EFI partition (`/boot`, FAT), outside btrfs. Pacman hooks (`00-boot-backup-pre`, `zy-boot-backup-post`) copy it into `/var/lib/boot-backup` before and after each transaction, so every snapshot holds the kernel that matches its `/usr/lib/modules`.

### Look at snapshots

```
sudo snapper -c root list                      # numbers, dates, pre/post pairs
sudo snapper -c root status 530..531           # files changed between two snapshots (pre..post of an update)
sudo snapper -c root diff 530..0 /etc/fstab    # one file: snapshot 530 versus now (0 = the live system)
sudo btrfs filesystem du -s -h /.snapshots/*/snapshot   # "Exclusive" = what removing it would free
```

### Get one file back (the system keeps running)

```
sudo cp -a /.snapshots/530/snapshot/etc/pacman.conf /etc/pacman.conf
sudo snapper -c root undochange 530..0 /etc/pacman.conf   # same, via snapper
```

### Undo a bad update that still boots

Prefer fixing it with pacman (`pacman -U /var/cache/pacman/pkg/<old>.pkg.tar.zst`, the cache is kept). If you really want the whole system back, use the procedure below: a running system cannot replace its own `@`.

### Go back to a snapshot (system broken or unwanted update)

Boot a live USB, then (names are this machine's: btrfs on LVM `ArchinstallVg-root`, ESP `/dev/nvme0n1p1`; `N` = the snapshot, e.g. the `pre` one of the bad update):

```
vgchange -ay                                   # activate the LVM volume group
mount -o subvolid=5 /dev/mapper/ArchinstallVg-root /mnt
mv /mnt/@ /mnt/@.broken
btrfs subvolume snapshot /mnt/@.broken/.snapshots/N/snapshot /mnt/@
rmdir /mnt/@/.snapshots && mv /mnt/@.broken/.snapshots /mnt/@/.snapshots
mount /dev/nvme0n1p1 /mnt2
rsync -rt --delete --modify-window=1 /mnt/@/var/lib/boot-backup/ /mnt2/   # matching kernel back on the ESP
umount /mnt2 /mnt
```

Reboot. When the system works, remove the old tree (from the live USB or after mounting the top level again): `btrfs subvolume delete /mnt/@.broken`. `/home` and your other subvolumes were never touched, so files saved since the snapshot stay. Packages installed since then disappear, and `/etc` returns to its state at `N`.

This procedure has not been tried on this machine: run it once, from a live USB with a spare snapshot, before you depend on it. `snapper rollback` is deliberately not used; it only works with the openSUSE subvolume layout, and this system boots `rootflags=subvol=@`.

### Housekeeping

```
sudo snapper -c root create -d "before X"       # your own restore point
sudo snapper -c root delete 100-120            # remove snapshots by number
sudo snapper -c root cleanup timeline          # apply the retention limits now (also: cleanup number)
sudo btrfs filesystem usage /                  # real free space (df is misleading on btrfs)
```

Limits live in `/etc/snapper/configs/root` (not managed by Ansible).

## Behavior to know

- **Config is copied, not linked.** Files from `roles/*/files/` are copied into `$HOME`, so the repo can
  be moved or deleted without touching the running system. Edits made directly in `~/.config` are
  overwritten by the next `apply`; the old version is kept next to the file as `<name>.<id>~`
  (`./taskw backups` lists these, `./taskw backups-clean` deletes them). Change the repo copy to make a change permanent. Files deleted from the repo are not deleted from `$HOME`.
  Symlinks left by older versions of this playbook are replaced with real copies.
- **`check` on a fresh machine fails at services**, because packages are not installed in a dry run
  and their systemd units do not exist yet. On a new machine run `apply` first; use `check` on a
  machine that is already set up.
- **Upgrades:** `apply` starts with a full `pacman -Syu`, so it can take a while on a stale system.
- **SDKMAN** is installed with its official script (not packaged); nvm and pyenv come from pacman.
- **Docker:** the user is added to the `docker` group (works without `sudo` after the next login).
  Members of that group effectively have root access.

## Plain Ansible (without Taskfile)

```bash
cd ansible
ansible-galaxy collection install -r requirements.yml
ansible-playbook site.yml --check --diff --ask-become-pass
ansible-playbook site.yml --ask-become-pass
ansible-playbook site.yml --skip-tags hardware   # everything except bare-metal roles
```
