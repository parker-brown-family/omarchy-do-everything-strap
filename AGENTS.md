# Do Everything Strap

What it does: `README.md`. What agents are told: `skill/SKILL.md`.

- **The skill and the strap are one thing.** A change to what `bin/strap` accepts, or to what a card means, changes `skill/SKILL.md` in the same commit. `tests/test_skill.py` fails when they disagree.
- **A rule agents keep breaking becomes a refusal in `bin/strap`,** with a message that says what to do instead.
- **Nothing about one person goes in this repository.** What one person wants lives in their own `~/.config/strap/preferences.md`. Examples and tests use invented names.
- Only `bin/strap` writes the list. The window runs it.
- Everything on a card was written by an agent: show it as plain text, or escape it.
- No symbolic links: Omarchy refuses to install a plugin that holds one.
- Never open the strap on someone's desktop to check work. `tests/render.sh` draws it on a private display, and the tests press real keys there.
- The shell caches plugin code. After a change run `omarchy restart shell`.
