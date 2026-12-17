# 🏈 Sleeper Fantasy Football Weekly Summary

A set of Ruby scripts to generate comprehensive fantasy football weekly summaries from the Sleeper API and create fun, family-friendly LLM prompts for generating engaging league reports.

## Scripts Overview

### 1. `bin/weekly_summary` - Main Data Extractor
**Object-oriented version** that fetches and analyzes weekly fantasy data with dotenv support:

- **Matchup analysis** - Winners, margins, player performances
- **Transaction tracking** - Waiver wire activity, adds/drops
- **League standings** - Win/loss records, points for/against
- **Bench analysis** - Points left on the bench
- **Last place tracking** - Bottom teams for friendly ribbing

### 2. `bin/generate_llm_prompt` - Fun Summary Generator
Creates structured prompts for LLMs to generate entertaining weekly summaries with:

- **Family-friendly banter** - Playful trash talk and commentary
- **Madison Beer quote of the week** - Pop culture integration
- **"Danielle Last Place Watch"** - Personalized tracking section
- **Transaction impact analysis** - Did waiver moves pay off?
- **Bench regret analysis** - Should've started players, limited to changes the roster allows
- **Season facts** - rankings, records, streaks and earlier meetings calculated from every game,
  so the recap never has to guess whether something was the "biggest of the season"
- **Playoff picture** - after the last regular-season week, who just missed and which single lineup
  choice would have changed the field
- **Playoff awareness** - byes, quarterfinals through the championship, consolation games, and
  who can still finish last
- **Family angles** - how each pair of opponents is related, including through a spouse or partner
- **Lineup reminders** - built from the real NFL schedule, so Saturday and holiday games aren't missed
- **Quote memory** - won't repeat a Madison Beer quote until all have been used
- **Manager notes and league history** - see `config/README.md` for `manager_notes.yml`
  and `league_history.yml`, which surface rookie/returning-manager context, championship
  rematches, and repeat-sacko storylines automatically
- **One-off weekly notes** - pass `--note "TEXT"` (repeatable) for context that only matters
  for a single generation (a suppression, a callout, a travel note); see `config/README.md`
- **Unbeaten & Winless Watch** - automatically calls out the league's last remaining unbeaten
  team(s) and winless team(s) each week, computed straight from standings

### 3. `bin/full_weekly_report` - One-Command Report
Runs the full pipeline end to end: fetches the week's data, builds the LLM prompt, pipes it
to a headless LLM CLI (`claude -p` by default) to generate the actual recap, and copies the
result straight to your clipboard as rich text (bold/italics intact) ready to paste into an
email. macOS only.

```bash
SLEEPER_LEAGUE_ID=YOUR_LEAGUE_ID bin/full_weekly_report

# Print the HTML instead of copying it
bin/full_weekly_report --no-copy

# Use a different headless LLM CLI
bin/full_weekly_report --llm "codex exec"
```

### 4. Claude skill
`.claude/skills/weekly-recap` lets Claude run this pipeline and write the recap in a chat, so you
can revise it there. It uses the same scripts and config as the command line.

## Quick Start

### Basic Usage
```bash
# Using environment variable (no arguments needed!)
SLEEPER_LEAGUE_ID=YOUR_LEAGUE_ID bin/weekly_summary

# Generate data + LLM prompt in one command
SLEEPER_LEAGUE_ID=YOUR_LEAGUE_ID bin/weekly_summary | bin/generate_llm_prompt

# Or skip straight to a clipboard-ready recap
SLEEPER_LEAGUE_ID=YOUR_LEAGUE_ID bin/full_weekly_report

# Using .env file (even simpler)
echo 'SLEEPER_LEAGUE_ID=YOUR_LEAGUE_ID' > .env
bin/weekly_summary
```

### Save to Files
```bash
# Save JSON data
bin/weekly_summary LEAGUE_ID 1 --out week1_data.json

# Generate prompt from saved data
bin/generate_llm_prompt --input week1_data.json --output week1_prompt.txt
```

## Detailed Usage

### Weekly Summary Script
```bash
bin/weekly_summary [LEAGUE_ID] WEEK [OPTIONS]

Arguments:
  LEAGUE_ID    Sleeper league ID (optional if SLEEPER_LEAGUE_ID env var is set)
  WEEK         NFL week number, or 'auto' for current week

Options:
  --out PATH   Save JSON output to file
  --verbose    Enable detailed logging

Environment Variables:
  SLEEPER_LEAGUE_ID    Default league ID (can be overridden by command line)
```

### LLM Prompt Generator
```bash
bin/generate_llm_prompt [OPTIONS]

Options:
  --input PATH    Read JSON from file instead of STDIN
  --output PATH   Write prompt to file instead of STDOUT
  --help         Show help message
```

## Architecture

The refactored codebase uses clean, modular classes:

- **`SleeperAPI`** - HTTP client for Sleeper API endpoints
- **`PlayerService`** - Player data management and caching (24hr cache)
- **`LeagueService`** - League operations (users, rosters, matchups)
- **`MatchupAnalyzer`** - Analyzes games, determines winners/margins
- **`TransactionAnalyzer`** - Lists the moves that could have affected the week's games. Claims
  that clear after Monday night count toward the next week, and failed claims are kept separate
- **`PlayoffBracket`** - Names each playoff and consolation game and its stakes
- **`SeasonFacts`** - Calculates season-wide rankings, records, streaks and matchup history
- **`LineupOptimizer`** - Finds the best lineup a manager could legally have started
- **`PlayoffPicture`** - Works out how the playoff field was decided
- **`FamilyAngles`** - Finds how two opponents are related, from `config/relationships.yml`
- **`NFLSchedule`** - Lists the days of a week's NFL games
- **`QuoteHistory`** - Tracks which quotes have been used in `config/quote_history.yml`
- **`WeeklySummaryGenerator`** - Coordinates all services
- **`LLMPromptGenerator`** - Creates structured prompts for LLMs, including one-off `--note`
  text and the automatic Unbeaten & Winless Watch

## Sample Output Structure

The JSON output includes:
```json
{
  "league_id": "...",
  "week": 1,
  "league_info": { "name": "...", "total_rosters": 8 },
  "matchups": [...],           // Detailed matchup analysis
  "transactions": {...},       // Waiver wire activity
  "standings": [...],          // Current league standings
  "last_place_watch": [...],   // Bottom teams for tracking
  "season_facts": {...},       // Calculated rankings, records, streaks, lineup decisions
  "playoffs": {...}            // This and next week's playoff games (playoffs only)
}
```

## Features

✅ **Rich Data Extraction** - Comprehensive fantasy data analysis
✅ **Clean Architecture** - Modular, testable, maintainable code
✅ **Smart Caching** - 24-hour player data cache (5MB+ file)
✅ **Error Handling** - Graceful API error handling
✅ **Flexible Output** - JSON to stdout, files, or piped commands
✅ **LLM Integration** - Structured prompts for AI-generated summaries
✅ **Family-Friendly** - Designed for fun league banter

## Requirements

- **Ruby 2.7+** (uses built-in JSON, Net::HTTP, URI)
- **Internet connection** for Sleeper API
- **Valid Sleeper league ID** (public leagues only)
- **Optional:** dotenv, rspec, rubocop gems for development

## Setup & Installation

```bash
# Clone/download the project
cd sleeperapp

# Install development dependencies (optional)
bundle install

# Set up your league ID
cp .env.example .env
# Edit .env and set your SLEEPER_LEAGUE_ID

# Run tests (optional)
bundle exec rspec

# Run linter (optional)
bundle exec rubocop
```

## Examples

### Generate Current Week Summary
```bash
# Using environment variable (simplest - no arguments needed!)
SLEEPER_LEAGUE_ID=1234567890000000000 bin/weekly_summary

# Using .env file (recommended for regular use)
echo 'SLEEPER_LEAGUE_ID=1234567890000000000' > .env
bin/weekly_summary

# Or with command line argument
bin/weekly_summary 1234567890000000000 auto
```

### Create Fun LLM Prompt
```bash
# Full pipeline: data extraction → LLM prompt generation (simplified!)
SLEEPER_LEAGUE_ID=1234567890000000000 bin/weekly_summary | bin/generate_llm_prompt

# Or using .env file
bin/weekly_summary | bin/generate_llm_prompt
```

### Save Everything
```bash
# Save data and prompt separately
bin/weekly_summary 1234567890000000000 1 --out week1.json
bin/generate_llm_prompt --input week1.json --output week1_prompt.txt

# Or using .env file with custom defaults
echo 'SLEEPER_LEAGUE_ID=1234567890000000000' > .env
echo 'SLEEPER_DEFAULT_WEEK=1' >> .env
bin/weekly_summary --out week1.json
```

## Finding Your League ID

Your Sleeper league ID is in the URL when viewing your league:
```
https://sleeper.app/leagues/1234567890000000000/team
                            ^^^^^^^^^^^^^^^^^^^
                            This is your league ID
```

---

## API Reference

Uses the [Sleeper API](https://docs.sleeper.com/) - free, read-only, no authentication required.

**Rate Limit:** Stay under 1000 calls/minute to avoid IP blocks.

---

🏈 **Ready to generate some epic fantasy football content!** 🏈
