# tmux on Linux / macOS

## Install

| System | Command |
|---|---|
| Ubuntu / Debian / WSL | `sudo apt-get update && sudo apt-get install -y tmux` |
| Fedora / RHEL | `sudo dnf install -y tmux` |
| Arch | `sudo pacman -S --noconfirm tmux` |
| openSUSE | `sudo zypper install -y tmux` |
| macOS (Homebrew) | `brew install tmux` |

Check with `tmux -V`.

## Start Claude inside tmux

```bash
tmux new -s agents
cd ~/dev/my-project          # your project folder
claude --teammate-mode tmux
```

Optional `~/.tmux.conf`:

```tmux
set -g mouse on
set -g history-limit 50000
```

The keys and commands are the same as psmux (see `install-psmux-windows.md`, section "Everyday commands"), except that to force-stop on Linux you use `pkill tmux`.
