# claude-skills

Skills to use with your Claude installation. 

## Pre-Requisites

Some skills may require some additional tools, especially if you're running an Operating System like Windows.

### PowerShell 7

Install the latest version of PowerShell with WinGet.

```shell
winget install --id Microsoft.PowerShell
```

### PowerShell Multiplexer (psmux)

As the description of the official GitHub says, it's the real **tmux** for Windows. It's not a port, not a wrapper, not a workaround, but a native Windows terminal multiplexer built from the ground up in Rust.

To install it, you can use WinGet as well. 

```shell
winget install psmux
```

Then check if it's installed with:

```shell
tmux -V
```

If you can't use WinGet, there are alternative package managers: Chocolatey, Cargo,...

### Python

Some skills may include Python scripts, so you'll have to install the binaries. 

## Installation 

Clone into `~/.claude/skills` with the following command:

```bash
git clone https://github.com/vlec-be/claude-skills.git ~/.claude/skills
```

You can still clone the repository elsewhere and create symbolic links for the skills you want to use. Let's assume your skills are located in another folder of your home directory (specific to your developments). The command would be something similar as:  

```bash
ln -s ~/dev/claude-skills/a-skill ~/.claude/skills/a-skill
```

**Path order**: the first parameter of the `ln` command is the existing target then the link name.

## Skills 

...
