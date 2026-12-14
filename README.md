# Chungus

A World of Warcraft addon suite that, to a first approximation, wrote itself.

> **Honest disclaimer, up front.**
> About seven lines in every ten here were produced by a language model that I
> prompted, squinted at, and occasionally yelled at. The other three are mine.
> I have not audited the seven. That is the deal. It works, mostly, and
> `/reload` is one keystroke away.
>
> If you find something beautiful, I probably wrote it.
> If you find something cursed, assume it came out of the seven.

## Why this exists

I wanted profile management for my addons and I did not want to spend a weekend
writing `SavedVariables` plumbing by hand. So I described what I wanted, said
"continue" a lot, and shipped the result. The ratio is roughly 30/70 human to
machine, give or take a confidence interval. You are welcome to guess which
functions are which.

## What's in the box

| Addon | What it does | Confidence |
| --- | --- | --- |
| **Chungus** | Profile manager platform and shared core for all `Chungus*` modules. `/chungus` opens it. | Reasonable |
| **ChungusSetup** | Per-addon profile actions: slash commands, native APIs, savedvar snapshots. | Depends |
| **ChungusChat** | Placeholder module. Chat features "to come". Very much to come. | Aspirational |
| **ChungusTweaks** | Individual UI tweaks. Owns the quest log window (1.12 style) with a resizable list, details pane, width, remembered position, and a **Tweaks** tab. | Tested | 

All are `Interface: 16001` and the satellites depend on `Chungus`.

`ChungusTweaks` carries its copy of Forevermore Classic UI's quest log module
(MIT, Akira GTX) so the window does not depend on that addon: it reuses the
classic border/scrollbar helpers and Blizzard's own quest info renderer, and
switches Forevermore's own quest log option off while it is installed (one
chat line the first time). Settings live in `ChungusTweaksDB.defaults`, or in
`profile.moduleData.ChungusTweaks` when a Chungus profile is applied.

The quest log's **Tweaks** tab sets the line count (default 12, 1-32 bounds
editable), the details height, the width, and the chain page. In the window
itself, drag the splitter between the list and the details for the line
count, the corner grip for the size, and the title bar to move it; the size
and position are saved with the rest of the settings.

With the **QuestChain** addon installed (GPL-3.0) the detail box gets a
Details/Chain toggle showing the selected quest's chain from QuestChain's own
data and chain walk, state per step (done, in your log, available, locked),
hover details, and a click on a logged step opens it. Nothing from QuestChain
is copied or required: without it the window is unchanged and no pad is
added.

## Install

1. Copy the `Chungus`, `ChungusChat`, and `ChungusSetup` folders into
   `Interface/AddOns/` (or run `./rotate.sh deploy` to deploy `Addons/`).
2. Restart the client (or `/reload` if the addons are already loaded).
3. Type `/chungus`.

That's it. There is no installer, no dependency manager, and no onboarding
wizard. There is barely a plan.

## Using it

- `/chungus` — open the main window.
- Profiles are per-addon; `ChungusSetup` exposes the actions for each module.
- Saved variables: `ChungusDB` (account) and `ChungusCharDB` (per character).

## Development

`Addons/` is the source of truth; the game folder is a deployment target.
`rotate.sh` does the round trip:

- `./rotate.sh deploy ["commit message"]` — commits source changes, tars the
  live `Chungus*` folders into `Backups/`, replaces them with `Addons/`, and
  records the deployed commit.
- `/reload` (a full client restart when a brand-new addon folder appears), then
  test.
- `./rotate.sh mark [tag]` — tags the deployed commit as verified working
  (default `working/YYYY-MM-DD_HHMM`).
- `./rotate.sh restore` — puts the pre-deploy live addons back (or pass an
  archive); `./rotate.sh list` shows backups and tags.
- `./rotate.sh status` — source vs live, TOC versions, last deploy.

`Backups/` is ignored by git and holds the exact live files, so a broken build
can be rolled back even when git or the UI is in a bad state. Tags are the
long-term record of builds that were verified in game. Restoring addon code
does not roll back SavedVariables.

## Status

Version 2.1.0. Features get added when I feel like it and when the model feels
like cooperating. Bug reports are welcome; please include whether the bug looks
like the work of a careful human or the work of the other seven-tenths.

## Lineage

Generated in collaboration with an AI, reviewed by a human with limited patience.
If you contribute, you may use whatever tools you like — I certainly did.

## License

Do what you want with it. Attribution optional. Understanding optional.
