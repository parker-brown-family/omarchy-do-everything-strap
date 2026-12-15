# Setting the strap up for someone

For the agent of a person who has just installed the plugin, or typed `/strap setup`. At the end `strap` works in a terminal, `/strap` works in their agent, and one file says how they want it used.

Run it again at any time: look at what is already there and change only what is missing or wrong.

## 1. Link it

`PLUGIN` is the folder that holds this `skill/` folder, usually `~/.config/omarchy/plugins/brownfamilysports.strap`.

```bash
mkdir -p ~/.local/bin && ln -s "$PLUGIN/bin/strap" ~/.local/bin/strap
mkdir -p ~/.claude/skills && ln -s "$PLUGIN/skill" ~/.claude/skills/strap
```

Codex reads `~/.codex/skills`, and several others read `~/.agents/skills`: link it there too when they use one. If something is already at either end and isn't this plugin's, stop and ask. Links, not copies, so an update reaches them. Check that `strap path` answers; if not, `~/.local/bin` is missing from their PATH.

## 2. Look before you ask

Read what they have already written down: their own agent instructions (`~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`), and the names of their project folders. Guess their answers from that. Don't open mail, messages or anything holding keys.

## 3. Ask once

One message, with your guesses filled in so they can say "yes" or fix a word:

1. **What are you about?** Three to eight initiatives: not projects, but why the projects exist. Day job, Garden, The band.
2. **Where do other things go?** Bugs an agent notices, ideas, work to review.
3. **What is always yours, and what should never be a card?**
4. **May I change two settings?** A key that opens the strap (Super+D, if it is free), and a hook that tells Claude Code what you ticked when it starts.

## 4. Write their file

`~/.config/strap/preferences.md`, short, in their words. This one is an example: take its shape and none of its facts. Write only what they told you or their own files say, and leave out a section they had no answer for.

```markdown
# How I want my strap used

## Me
Called Sam. Say "you" on a card. Weeks start on Monday. Easter is the western one.

## What goes on it
Always mine: anything that spends money, anything sent in my name.
Never a card: reviewing code. Ask me in the chat.

## Where other things go
Bugs: GitHub issues on the project. Ideas: ~/notes/ideas.md.
Where work stopped: handoff.md in the project folder.

## How I like a card
Short titles. No priority unless I say one.
```

Then each initiative, in the order they said them:

```bash
strap initiative "Garden" --about "Beds, trees and the shed"
```

## 5. The two settings, if they said yes

Back each file up first, add to it, and leave the rest alone.

The key, in `~/.config/hypr/bindings.lua`, after checking that nothing has it (`hyprctl binds`):

```lua
o.bind("SUPER + D", "Do Everything Strap", "omarchy-shell strap summon")
```

The hook, in `~/.claude/settings.json`, added to the `SessionStart` list when there is one:

```json
{ "hooks": { "SessionStart": [ { "matcher": "startup|resume", "hooks": [ { "type": "command", "command": "~/.local/bin/strap news 2>/dev/null || true", "timeout": 5 } ] } ] } }
```

## 6. Finish

Say what you linked, what you wrote and what you changed. If they told you something that needs doing, put that on as the first card, with `--asked` and their words. Never add a sample card: the first thing they see should be true.
