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
| `20_storage` | btrfs, LVM, snapper (root and home configs), zram swap config (bare metal only) |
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
