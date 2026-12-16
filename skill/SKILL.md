---
name: strap
description: The Do Everything Strap, the desktop list of things only the person can do. Use when they type /strap with anything after it, often dictated and often several things at once ("make a todo for picking this up next week", "just got off the phone with a friend, we're planning a climbing trip after Easter, build us a page for it"); on /strap setup; when they say "put it on the strap", "todo for me", "remind me to", "what's on my strap"; when a session opens with "Answered on the Do Everything Strap"; when you finish something that is on it; and when your work is stuck on something only they can do that will outlive the chat. Not for your own plan, follow-ups, progress or ideas.
argument-hint: what you want, in your own words, or setup
---

# The Do Everything Strap

The person looks at this list to see what needs them. Each card that doesn't makes the rest easier to ignore, so most things you think of adding don't belong. They never type a card; you write it with `strap`, and they tick it, move it or say no. Never edit its JSON.

**Read `~/.config/strap/preferences.md` first.** It is theirs: what they are about, where other things go, how they want cards written. Where it disagrees with this page, it wins. When it isn't there, carry on with this page alone and offer `/strap setup` in one sentence.

`/strap setup`, or no `strap` command on this machine: follow `setup.md` beside this file.

## They asked: /strap and some words

What they typed is raw. Sort it before you write anything.

1. **Split it.**
   - What needs their hands, their eyes or their decision is a card.
   - What you can do is yours: do it now. It is never a card. If this is the wrong folder for it, say which folder an agent should start in.
   - The rest (who, when, why) goes into the card's fields.
2. **Look first.** `strap ls` and `strap initiatives`. If the card is already there, edit it or add a step, and give it `--asked` with their new words. If its finish line would have to change, it is a different card.
3. **Work the dates out.** Run `date`. "Next week" is Monday of next week. A day they want to *begin* is `--from`, and the card stays out of their way until then; a day it must be *finished* is `--due`. The day they name is often the event's, not the task's: a trip after Easter is settled before Easter. When it could be either, choose the one that shows the card sooner, because a card too early costs a glance and one too late costs the trip. Look up a feast or a holiday, never recall it; Easter has two dates, western and Orthodox. Say which day you used.
4. **Make it work cold.** They may open it in three weeks with no memory of this chat. Every card carries a handoff (below), so an agent that was never here can pick it up.
5. **Read it back** in a sentence or two: what the card says, the day, and what you are doing yourself. Ask one question only when you can't tell what the thing is. A wrong detail costs them one sentence; a form costs them the idea.

### "/strap make a todo for picking this marketing work up next week"

"This" is the work in front of you. Write down where it stands first, then one card, in an initiative that exists.

```bash
strap add "Pick the marketing push back up" --by claude \
  --asked "make a todo for picking this marketing work up next week" \
  --from 2026-12-21 --initiative "Day job" --project ~/code/shop \
  --why "Two posts are drafted and nobody has been written to" \
  --done-when "the first post is out and five people have been written to" \
  --artifact "The two drafts=/abs/path/drafts.html" \
  --handoff ~/code/shop/handoffs/HANDOFF-2026-12-15-marketing.md
```

### "/strap just got off the phone with a friend, we're planning a climbing trip after Easter, build us a page for it"

Two things. The page is yours: build it. Agreeing the days is theirs. They want the page now, so the *trip* is after Easter and the planning is not: `--due`, not `--from`. Put the card on first, so the plan survives whatever happens to the page.

```bash
strap add "Settle the climbing trip dates with your friend" --by claude \
  --asked "we're planning a climbing trip after Easter" \
  --due 2027-03-28 --why "You agreed it on the phone on December 14" \
  --done-when "you have both said yes to the same days" --handoff -
strap artifact s25 "Planning page" https://climbing.example.com --primary
```

No initiative fits a climbing trip, so leave it off and say so. Only they name a new one. They didn't give the friend's name: say "your friend", never a guess.

## They didn't ask: you think it belongs

Nearly always, no. All four must be true:

- **Only they can do it:** their sign-in, money, signature, body, taste or word to a person.
- **It will outlive this conversation.** If they are here, ask them here.
- **They can act on it cold,** from the card and its files alone.
- **You can name what it holds up.**

| You have | Where it goes |
|---|---|
| your own plan or next steps | your own task list |
| something broken you noticed | the project's issue tracker |
| finished work to look at | your reply |
| an idea, or "might be nice" | nowhere; say it if they're here |
| five things from one job | one card with steps |

Then say why, and they will see it on the card:

```bash
strap add "Sign in to the bank again" --by claude --needs-them "The bank sends the code to your phone" \
  --why "Two invoices can't be matched until it's done" --done-when "the bank opens signed in" --project ~/code/books \
  --handoff ~/code/books/handoffs/HANDOFF-2026-12-15-bank-sign-in.md
```

The command refuses a card with neither `--asked` nor `--needs-them`, one with no handoff, a near copy of an open card, a fourth unasked card from one folder, and a card too big to read (4,000 characters in one field, 40 files, 60 steps: attach a file or the folder instead). The list itself stops at 500 cards, 60 initiatives or about 1 MB, and then takes nothing new until finished cards come off with `strap rm s4`; ask before you take off a card another agent made. A refusal means the card is probably wrong. `--asked` is a quotation, and they see it under YOU SAID: never put words in it they didn't say.

## The handoff: every card has one

They drag the agent button onto a card, and the agent they chose in Omarchy, which may not be your kind, opens in the card's `--project` folder, reads the handoff and starts. That agent knows nothing you don't write down, so write the handoff for it:

- **Where it stands:** what is true now, and how you know.
- **What is left:** for an agent, in order. Then the person's own part, which the agent makes ready and leaves.
- **Where things are:** whole paths, links, the command that shows it working.
- **What not to do again,** and why.

Put it where the project keeps its handoffs and name the file. When there is no such place, pass `--handoff -` and write the text to standard input; the strap keeps it beside the list. One file can serve several cards from the same work. Say what you don't know. A handoff that only repeats the card is worse than none, because the next agent trusts it.

When the work moves, so does the handoff: edit the file, or `strap edit s1 --handoff -` again. A step uses its card's, unless you give it one.

### You were opened by pickup

Your first message names a note. Read it before anything else: it has the card and how to start.

Dropped on an initiative, the button gives you all its open cards; `strap show "Garden"` prints them again. Take one at a time, starting with the first you can move, and ask before the next. The rest of this holds for each card.

Their drop is the go for that one task. Read the handoff, check it against the folder, run `strap status s1 doing --by YOUR-NAME`, say where it stands in a few lines, and do the part that is yours. Get their part ready and say what is left for their hands. Before you stop, update the handoff and set `waiting` or `done`.

## The rest of a card

```bash
strap add "Book the hall" --by claude --parent s1 --why "The date depends on it" --done-when "the booking is confirmed"
strap edit s1 --due 2026-12-18 --expects "Sam" --priority 1 --difficulty easy
strap status s1 waiting
strap done s1 --by claude
strap show s1
strap lint
```

- **Title:** as they would say it. **Why:** what it holds up. **Done when:** something they could check by looking.
- `--expects` is a person waiting on it. `--priority` is 1 to 3. Leave out what you don't know; the card says "no date" or "not rated", which is true.
- `waiting` means the next move is theirs. `--due` and `--from` answer with the weekday: check it.

## Pick up their answer

`strap news` prints what they ticked, turned down or reopened for this folder, and nothing when there is nothing. Run it when you start, unless a hook already did.

1. Not yours to carry on from? Leave it.
2. `strap take s1 --by claude` before acting. A refusal means another agent has it.
3. "Not doing this" is final. Stop that work and don't put it back.

Their ticks and their order are theirs. `--by person` is the window's, never yours.

## When they correct a card you wrote

Change the card, then ask what would have stopped it. If the answer is about them, add one line to their preferences file and say you did. If the strap itself is at fault, that is an issue on its repository.
