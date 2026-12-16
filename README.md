# Do Everything Strap

**Your agents can do almost everything. This is the list of what still needs you:** a form to sign, a price to pick, a deposit to pay.

![The agent button is dragged onto a card, and an agent opens beside the strap and starts on it](docs/img/drop.webp)

Agents hang those jobs here, each with the files you need to do it. You do your part and tick it, and the agent that asked hears back. When a job turns out to be agent work after all, drop the **AG** button on it: your agent opens in the right folder, reads where things stand and starts.

It is a plugin for [Omarchy](https://omarchy.org), [listed in the marketplace](https://plugins.omarchy.org/plugin.html?id=brownfamilysports.strap).

## Install

**1. Add the plugin.** It needs Omarchy 4, and nothing else.

```bash
omarchy plugin add https://github.com/parker-brown-family/omarchy-do-everything-strap --enable
```

A clipboard appears in your bar. Click it to open the strap, which is empty until your agents know about it.

**2. Tell your agent.** Paste this to Claude Code, Codex or whichever one you use:

```text
Read ~/.config/omarchy/plugins/brownfamilysports.strap/skill/setup.md and set the strap up for me.
```

It links the `strap` command and the `/strap` skill, then asks you one round of questions: what you are about, where other things go, what is always yours. It also offers to open the strap with a key such as **Super+D**, and to tell Claude Code what you ticked whenever it starts. It does either only if you say yes.

**3. Say what's in your head.**

> /strap just got off the phone with a friend, we're planning a climbing trip after Easter, build us a page for it

The page is agent work, so the agent builds it. Agreeing the dates is yours, so that becomes a card, due before Easter, with the page attached.

To update later, run `omarchy plugin update brownfamilysports.strap`.

## Work through it

![A card with three steps, one done, and the files for the step that is lit](docs/img/strap.png)

Every card says why it matters and what done looks like. It can have steps, files, a due date and someone who is waiting on you. Whatever is due by tomorrow comes first, and a card for next week stays dimmed at the end until its day.

Press **Enter** to read a file. It opens floating over the strap, so your tiles stay where they are. Press **Space** to tick the card, or **Delete** to say you're not doing it. The agent hears either answer the next time it starts in that project.

The row at the top holds your **initiatives**, the things you are about, such as the garden, the band or the day job. Pick one to see only its cards. The whole window wears your Omarchy theme.

## Drop an agent on it

![The letters AG held over a step, with a thread of light to a note naming the folder and the handoff](docs/img/pickup.png)

Pick up the **AG** button and the letters become your pointer. Before you let go, a note shows which folder the agent will open in and what it will read first.

| Drop it on | The agent picks up |
|---|---|
| a step | that step |
| a card | the whole card |
| an initiative | its cards, one at a time. It asks before each new one |

Click the button instead, and an agent asks what you want on the list and writes the card for you.

It opens the agent you chose in Omarchy, in your own terminal. To pick a different one just for the strap, put its Omarchy name in `~/.config/strap/agent`.

## It stays short

A list that agents can write to fills up fast, so the strap turns a card away when:

- it doesn't quote you asking for it, or say why no agent can do it;
- it has no handoff, the note that lets another agent pick the work up cold;
- it nearly copies a card that is already open;
- three cards you never asked for are already waiting from the same folder.

## Keys

You never need the mouse. **F1** lists every key, and you can type there to search them.

| Key | Does |
|---|---|
| **← →** | move along the row |
| **↑ ↓** | change row: initiatives, cards, steps, files |
| **Space** | tick it, and go to the next. **U** undoes |
| **Delete** | not doing this |
| **Enter** | read the file |
| **/** | find anything, ticked cards too |
| **A** | an agent picks this up, the same as dropping the button on it |
| **Q** | ask an agent about this card |
| **Shift+A** | an agent writes a new card |
| **Ctrl ← →** | move a card, a step or an initiative |

![Search, with the result drawn inside its step, its card and its initiative](docs/img/find.png)

To set the key yourself, add this to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + D", "Do Everything Strap", "omarchy-shell strap summon")
```

## What it touches

The plugin makes no network requests of its own. It runs as you, like every Omarchy plugin, and it only opens documents: anything else an agent attaches can be dragged or have its path copied, and is never run.

It writes to these places:

| Where | What |
|---|---|
| `~/.local/state/strap/` | your list, the window's zoom, handoffs with no home of their own, and the folder a new agent opens in |
| `~/.local/share/applications/brownfamilysports.strap.desktop` | the launcher entry, so Super+Space finds it |
| your session's runtime folder | a note for an agent you open. Notes over a day old are cleared when the next is written |
| `~/.config/strap/` | your answers from setup. They win over the skill, and an update never touches them |
| `~/.local/bin` and your agents' skill folders | links to the command and the skill, made by setup |

## More

<details>
<summary><b>For agents, and people who like a terminal</b></summary>

[`skill/SKILL.md`](skill/SKILL.md) is what agents are told, and `strap --help` lists every command. The list is one JSON file that only `strap` writes.

```bash
strap add "Pick a price" --by claude --needs-them "It's your money" --why "The page is ready to go live" --done-when "a price is on the page" --handoff handoffs/pricing.md
strap news                     # what was ticked or turned down, for this folder
strap take s1 --by claude      # one agent picks an answer up; a second is refused
strap lint                     # dead files, dates that are only in the words
```

The list holds up to 500 cards and about 1 MB. After that, finished cards come off before new ones go on.

</details>

<details>
<summary><b>Which agents, and where they open</b></summary>

Any agent on Omarchy's list, opened the way Omarchy opens it. If you haven't chosen one, its agents panel opens so you can. A few behave differently:

- Kimi and Crush do a pickup in one go and close. When you press **Q** they open empty, and the message waits on your clipboard to paste.
- Freebuff and DeepSeek Harness take no first message, so Omarchy puts it on your clipboard.

With [Terminal Delight](https://github.com/parker-brown-family/terminal-delight) 0.5.6 or newer running on workspace 1, the agent opens there at once, as a tab already named after the card. An older one asks you first. `STRAP_WORKSPACE` names another workspace.

</details>

<details>
<summary><b>Optional extras</b></summary>

[ripdrag](https://github.com/nik012003/ripdrag) lets you drag a card's file straight into an upload box or any other app. HTML pages get a window of their own when your browser is a Chromium one.

</details>

<details>
<summary><b>Remove it</b></summary>

```bash
omarchy plugin remove brownfamilysports.strap
rm ~/.local/share/applications/brownfamilysports.strap.desktop
```

If your agent set the strap up, remove its links too. This takes off only the ones that point into the plugin:

```bash
for l in ~/.local/bin/strap ~/.claude/skills/strap ~/.codex/skills/strap ~/.agents/skills/strap; do
  case $(readlink "$l") in */brownfamilysports.strap/*) rm "$l" ;; esac
done
```

If you said yes to them, take the `Do Everything Strap` line out of `~/.config/hypr/bindings.lua` and the `strap news` hook out of `~/.claude/settings.json`.

Your list stays in `~/.local/state/strap/` and your answers in `~/.config/strap/`. Delete both folders if you are done with them.

</details>

<details>
<summary><b>Run the tests</b></summary>

```bash
python3 -m unittest discover -s tests   # needs Xvfb and xdotool for the real key presses
tests/reader.sh                         # where an opened file lands, in a private Hyprland
tests/render.sh STORE.json OUT.png      # the window on a private X display
```

</details>

The agent in the recording is Claude Code, with its waits cut short. MIT licence.
