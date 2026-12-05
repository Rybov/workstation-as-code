# workstation-as-code

My Arch Linux + Hyprland workstation, described in Ansible.
The base system is installed with `archinstall`; this repo configures everything on top.

## Usage

Everything runs through [Taskfile](Taskfile.yml). `./taskw` uses `task` if it is installed,
otherwise it downloads a pinned, checksum-verified go-task.

```bash
git clone https://github.com/Rybov/workstation-as-code.git
cd workstation-as-code
./taskw setup      # install ansible and collections
./taskw check      # preview changes, nothing is modified
./taskw apply      # apply to this machine
./taskw            # list all tasks
```

Extra Ansible arguments go after `--`:

```bash
./taskw apply -- --tags desktop                # a single role
./taskw apply -- -e physical_machine=false     # skip bare-metal roles (VM)
```

| Task | What it does |
|---|---|
| `setup` | install Ansible and the required collections |
| `check` | dry run with diff |
| `apply` | apply the playbook |
| `backups` | list backup files left by `apply` (`<name>.<id>~`, `*.bak-*`) |
| `backups-clean` | delete them (asks first) |
| `drift` | read-only report: packages in the roles vs. this machine |
| `vm:setup` | install the host packages the VM needs |
| `vm:install` | boot the Arch ISO on a blank VM disk |
| `vm:boot` | boot the installed VM |
| `vm:reset` | undo everything since archinstall (keeps the installed system) |
| `vm:delete` | delete the whole VM, including the installed system |
| `vm:serve` | serve the working tree to the VM |

More: [ansible/README.md](ansible/README.md), [vm/README.md](vm/README.md).
