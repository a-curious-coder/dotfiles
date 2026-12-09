---
name: save-resources
description: 'File the links queued in ~/.claude/my-taste/resources-inbox.md as vault References notes. Use when the session start says saved links wait, or when Callum asks to save a link for later.'
---

Read `~/Desktop/the-vault/Vault style guide.md` before the first note.

For each line in `~/.claude/my-taste/resources-inbox.md` (a link Callum pasted, with what he said):
1. Look in `~/Desktop/the-vault/References/` for a note whose `source:` is the same URL (ignore `http`/`https`, `www.` and a trailing `/`). If one exists, delete the line.
2. Read the page. Use the `defuddle` skill, or the web-fetch agent.
3. Show Callum all candidates in one list: the URL and one line on what it is. Ask him which to keep. Delete the lines he drops.
4. For each kept link, write `~/Desktop/the-vault/References/<name of the thing>.md`:
   ```
   ---
   tags:
     - ai-drafted
   categories:
     - "[[Resources]]"
   topics:
     - "[[<what it is about>]]"
   source: <URL>
   ---
   <What it is, in one sentence.> <When it helps Callum or an agent, in one sentence.>
   ```
   Write in ASD-STE100. Keep the note to those two sentences.
5. Delete each filed line.

To save one link now, add it as a line, then do steps 1 to 5 for it.
