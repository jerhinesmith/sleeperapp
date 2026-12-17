---
name: weekly-recap
description: Write the weekly recap email for Justin's family fantasy football league (Grandma's Naked Reborn) from live Sleeper data. Use for "do the weekly recap", "week 15 report", "fantasy email", or edits to a recap draft.
---

# Weekly fantasy recap

The scripts in this repo fetch the data and build the prompt. You write the recap in
the conversation, so Justin can revise it there. `bin/full_weekly_report` still does the
whole job from a terminal and does not depend on this file.

Run everything from the repo root. Extra arguments are the week number and/or one-off
notes: "week 12, mention the Saturday games" means week 12 plus one `--note`.

## 1. Fetch the data

```bash
set -a; . ./.env; set +a          # dotenv may not be installed
D=$(mktemp -d)
bin/weekly_summary auto --out "$D/current.json" > /dev/null
```

Replace `auto` with the week number if one was given. Check the `week` in the result is
the week just played, and that its matchups have non-zero points. If not, fetch the right
week explicitly. State the week you are writing about.

If Sleeper is blocked ("host is not on the allow list", HTTP 403 from a proxy), don't look
for a way around it. Tell Justin that `api.sleeper.app` has to be an allowed website in his
Claude settings (Settings > Capabilities on claude.ai), or that he can run
`bin/weekly_summary auto --out week.json` in his terminal and say when it's done. Never write
a recap from memory or from invented numbers.

`standings` is *today's* table even when you fetch an older week.

## 2. Build the prompt

```bash
bin/generate_llm_prompt --input "$D/current.json" --note "..." > "$D/prompt.txt"
```

Use one `--note` per one-off note. Read the whole prompt. It carries the relationships,
pronouns, manager notes and section order from `config/`, and those are the house style.

This also picks the Madison Beer quote and records it in `config/quote_history.yml`, so it
won't repeat. Re-running a week keeps its quote. If Justin wants a different one, change that
week's line to another unused quote from `config/madison_beer_quotes.yml`.

## 3. Use the calculated facts

The prompt's Season Facts and Playoffs sections are calculated from every game this season.
Season rankings, streaks, earlier meetings, bench mistakes and playoff stakes must come from
them, because a guess here is how past recaps called the ninth-biggest win the "blowout of
the year". If you need a fact that isn't listed, calculate it from the JSON or leave it out.

`transactions` covers only moves that could have affected this week's games, so a claim from the
Tuesday after belongs in next week's recap.

The prompt also has next week's NFL schedule. If a note Justin gave disagrees with it, follow the
schedule and tell him.

## 4. Check what recent emails already said

If Gmail tools are available, read the last four recaps sent to
grandmas-naked@googlegroups.com (read only). Don't reuse their running jokes or stock phrases
without a new angle, and honor any correction or request a family member replied with.

## 5. Write it

Follow the prompt's sections and tone. Open with a subject line. First names, not Sleeper
usernames. Use they/them only if the config says so; if pronouns are missing, write around it.

## 6. Verify, then show it

Check every number, record, superlative, relationship and "last week" reference in the
draft against the JSON. Also count the jokes about each person (two at most) and the players
named per team (two, plus any in a lineup choice that decided the game). Fix or cut anything you can't confirm. Then show the subject and
recap in the chat, formatted so it pastes cleanly into Gmail, and list anything you
weren't sure of underneath, separate from the recap.

**Never send the email.** Create a Gmail draft only if Justin asks for one in this
conversation.

## Changing how recaps work

Standing changes belong in the repo: manager storylines in `config/manager_notes.yml`,
family ties in `config/relationships.yml`, names and pronouns in `config/team_mappings.yml`,
quotes in `config/madison_beer_quotes.yml`, and process changes in this file. Edit the file
and show the diff. Commit only when asked.
