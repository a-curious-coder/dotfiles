---
name: my-taste
description: 'Callum''s coding preferences, learned from his corrections. Use before you write, review or plan code in any project.'
---

Read `~/Desktop/the-vault/Engineering taste comes from corrected mistakes, not abstract rules.md`. Obey its rules. Use its warning format when a rule fits the work badly.

If `~/.claude/my-taste/inbox.md` has lines, tell Callum the count in one line and offer to merge them. To merge, process each line by the "Change this note" rules. The `after:` text is what Claude said just before Callum's words: use it to judge what he corrected. Drop a line that is about one task, not a general preference.
- `evidence`: add the date and project to the rule. Skip a line that the rule already records.
- `new`: add a rule only if Callum stated it as a general rule, or two lines from different sessions agree. Ask Callum about the rest.
- `conflict`: show the rule and the quote, and ask Callum which one stays.
Then delete each processed line.

When Callum corrects or confirms a coding choice in this session, update that note by its "Change this note" rules. Read `~/Desktop/the-vault/Vault style guide.md` before the first edit.

When a correction is the second one for the same rule, propose a check that fails on the mistake: a lint rule, a hook, or a case in the repo's `.claude/gauntlet`. Show it, and add it only after Callum has read it. A rule that needs judgment stays as text.
