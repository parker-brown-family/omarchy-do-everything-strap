# Do Everything Strap

Your agents can do a lot. This is the list of what they can't: the form to sign, the price to pick, the tile to look at.

It is an [Omarchy](https://omarchy.org) shell plugin. Agents put cards on it, each with the files you need to act. You never type a card. You tick it, move it, or say no, and the agent that asked hears your answer the next time it starts in that project.

![A card with three steps, one done, and the files for the step that is lit](docs/img/strap.png)

## Install

Needs Omarchy 4 and Python 3, which it already has. Everything else is optional: a coding agent chosen in Omarchy (`omarchy default agent`) for the buttons that open one, and [ripdrag](https://github.com/nik012003/ripdrag) for dragging a file out.

```bash
omarchy plugin add https://github.com/parker-brown-family/omarchy-do-everything-strap --enable
```

Then say this to your agent:

> Read ~/.config/omarchy/plugins/brownfamilysports.strap/skill/setup.md and set the strap up for me.

It links the `strap` command and the `/strap` skill, looks at how you already work, and asks you one round of questions: what you are about, where other things go, what is always yours. It offers to bind a key and to add a hook that tells Claude Code what you ticked, and does either only if you say yes.

Your answers go in `~/.config/strap/preferences.md`, on your machine. The skill reads that file first, and it wins wherever the two disagree. So the skill updates with the plugin, and what you taught it stays yours. When you correct a card, the agent adds a line there.

## Use

Type `/strap` and whatever is in your head:

> /strap just got off the phone with a friend, we're planning a climbing trip after Easter, build us a page for it

The page is the agent's job, so it builds it. Agreeing the days is yours, so that becomes a card, due before Easter, with the page attached.

A card says why it matters and what done looks like. It can have steps, a date, a day to start, someone who is waiting, a priority and a difficulty. One due by tomorrow goes to the front. One that starts next week waits at the end, dimmed, until its day. What nobody told the agent shows as "no date" or "not rated".

## The agent button

The AG button at the top is the only one that opens an agent. Click it, say what you want on the list, and an agent writes the card.

Or drag it onto something. Your agent pops up in the right folder, reads the right handoff and starts. Nothing asks if you are sure:

| Drop it on | The agent gets |
|---|---|
| a step | that step, with its card's folder and handoff unless it has its own |
| a card, or anywhere in the open card | that card, its folder and its handoff |
| an initiative | every open card in it with its handoff, in the folder most of them share. It starts on the first it can move, and asks before the next |

![The letters AG held over a step, which is lit, and a thread of light from its corner to a note naming the folder and the handoff](docs/img/pickup.png)

The letters come off the button and become your pointer. Over something you can drop on, a thread of light ties its corner to a note that says where the agent opens and what it reads, before you let go. Wait over an initiative to see its cards, or over a card to see its steps. **Esc** puts the button back.

It opens the agent you chose in Omarchy, the way Omarchy opens it: Claude Code, Codex, OpenCode or any other on its list. If you haven't chosen one, Omarchy's agents panel opens so you can. To give the strap an agent of its own, write its Omarchy name in `~/.config/strap/agent`. Kimi and Crush do a pickup in one go and close. Freebuff and DeepSeek Harness take no first message, so Omarchy puts it on your clipboard to paste.

## Initiatives

Above the cards are your **initiatives**: what you are about. A project is a folder; an initiative is why the folder exists. Pick one to see only its cards.

## What keeps it short

A list that agents can write to fills up. So `strap add` turns a card away when:

- it has no handoff: a Markdown file saying where the work stands, for an agent that was never there;
- it has no reason to be there. Every card quotes you asking for it, or says why no agent can do it, and you see which;
- it is nearly a copy of one already open;
- three cards you never asked for already wait from the same folder.

## Keys

The whole strap runs without a mouse. **F1** lists every key, and typing there filters them.

| Key | Does |
|---|---|
| ← → | along the row you are in: initiatives, cards or steps (**Shift** moves the card from anywhere) |
| ↓ ↑ | the next section: initiatives, cards, steps, files |
| [ ] | the initiative before or after, from anywhere; **0** shows all the cards |
| / | find anything, ticked cards too. **Enter** goes to the result, **Ctrl+Enter** opens its document |
| Space | tick what is lit and go to the next; **U** takes it back |
| Delete | not doing this |
| Ctrl ← → | move the lit card, step or initiative. A mouse can pull cards too |
| Enter | read the lit file, or the main file of what is lit |
| A | **pickup**: what dropping the agent button on the lit initiative, card or step does |
| Shift+A, + | **new**: an agent to add a card |
| Q | **ask**: an agent that knows this card and waits for your question |

![Search, with the result drawn inside its step, its card and its initiative](docs/img/find.png)

To call it from anywhere, in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + D", "Do Everything Strap", "omarchy-shell strap summon")
```

## Files

A file opens floating over the strap instead of taking a tile. HTML gets a browser window of its own when your browser is a Chromium one. Only document types open; anything else an agent attached can be dragged or its path copied, never run.

## For agents

`skill/SKILL.md` is what they are told, and `strap --help` lists the commands. The list is one JSON file, `~/.local/state/strap/strap.json`, written only by `strap`.

```bash
strap add "Pick a price" --by claude --needs-them "It's your money" --why "The page is ready to go live" --done-when "a price is on the page" --handoff handoffs/pricing.md
strap news                     # what was ticked or turned down, for this folder
strap take s1 --by claude      # one agent picks an answer up; a second is refused
strap lint                     # dead files, dates that are only in the words
```

Agents open through `omarchy-agent`, in your terminal. When [Terminal Delight](https://github.com/parker-brown-family/terminal-delight) is running on workspace 1 (`STRAP_WORKSPACE` names another), they open there instead: the tab is named after the card and the pane after what you dropped on, and from 0.5.6 it opens without asking. It checks with the strap that you really pressed, so an agent that claims you did still gets the question. What the agent needs to know is in a note, and its first message names the note. A **pickup** is the only one that starts work before you type: the drop is its go, for what you dropped it on and nothing wider. `/strap` itself works in any agent that reads skills.

## What it touches

The plugin makes no network requests of its own. It runs as you, like every Omarchy plugin, and writes:

- `~/.local/state/strap/`: your list, the window's zoom, handoffs an agent had nowhere else to keep, and the folder where **new** opens an agent;
- `~/.local/share/applications/brownfamilysports.strap.desktop`: so Super+Space finds it;
- one note for each agent you open on a card, or with **new** while an initiative is picked, in your session's runtime folder. Notes older than a day are cleared when the next is written.

Setup links the command and the skill into `~/.local/bin` and your agents' skill folders, and writes your answers to `~/.config/strap/`. The key and the hook are added only if you say yes.

## Remove

```bash
omarchy plugin remove brownfamilysports.strap
rm ~/.local/share/applications/brownfamilysports.strap.desktop
```

If your agent set the strap up, undo that too. These are links into the plugin, one for each agent you use, and this removes only those:

```bash
for l in ~/.local/bin/strap ~/.claude/skills/strap ~/.codex/skills/strap ~/.agents/skills/strap; do
  case $(readlink "$l") in */brownfamilysports.strap/*) rm "$l" ;; esac
done
```

Then take the `Do Everything Strap` line out of `~/.config/hypr/bindings.lua`, and the `strap news` hook out of `~/.claude/settings.json`, if you said yes to them.

Your list stays in `~/.local/state/strap/` and your answers in `~/.config/strap/`. Delete both folders if you are done with them.

## Tests

```bash
python3 -m unittest tests/test_strap.py tests/test_ask.py tests/test_open.py tests/test_skill.py
python3 -m unittest tests/test_keys.py  # real key presses on a private X display
tests/reader.sh                         # where an opened file lands, in a private Hyprland
tests/render.sh STORE.json OUT.png      # the window on a private X display
```

MIT licence.
