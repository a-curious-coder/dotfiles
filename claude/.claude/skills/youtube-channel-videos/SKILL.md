---
name: youtube-channel-videos
description: List every public video of one YouTube channel (names and URLs) and save them to a dated CSV. Use when the user gives a YouTube channel link or @handle and asks for all its videos, a list of its uploads, its video URLs or titles, or a file of them. Not for a single video (use youtube-insights) and not for downloading video content.
---

# youtube-channel-videos

Saves one row per video of a channel to
`<date>_<channel_name>_video_names.csv`, for example
`2026-11-15_3blue1brown_video_names.csv`.

## First: where the lists are saved

Before listing anything, ask the script where lists go on this machine:

```bash
uv run <this skill's folder>/scripts/channel_videos.py --where
```

- It prints a folder: that is where the file will go. Carry on.
- It exits with code 3 and "no folder has been chosen": stop and ask the user
  where they want their channel lists kept. Do not pick a folder for them, and
  do not fall back to the current folder. Then save their answer, once:

```bash
uv run <this skill's folder>/scripts/channel_videos.py --set-dir "<the folder they chose>"
```

The choice is kept in `~/.claude/youtube-channel-videos.json`, one per machine,
and every later run uses it. The script refuses to list a channel without it,
so this step cannot be skipped. If the user asks to change the folder, run
`--set-dir` again.

## Run it

The script is `scripts/channel_videos.py` beside this file. It reads only the
channel's listing pages through `yt-dlp`, needs no API key and downloads no
video.

With `uv` (it installs `yt-dlp` for the run by itself):

```bash
uv run <this skill's folder>/scripts/channel_videos.py "<channel URL or @handle>"
```

Without `uv`:

```bash
python -m pip install -U yt-dlp
python <this skill's folder>/scripts/channel_videos.py "<channel URL or @handle>"
```

Options:

- `--out-dir <folder>`: this one run's file goes there instead; the saved
  choice is left as it is. Only when the user asks for a different place.
- `--only videos` (or `shorts`, `streams`, or several): the default is all
  three. A channel keeps long videos, Shorts and live streams on separate tabs;
  one it does not have is skipped.
- `-v`: show yt-dlp's progress when something goes wrong.

The path of the CSV is the only line on standard output; counts per kind go to
standard error. Exit code 2 means nothing was found: check the handle.

## The file

Columns: `title`, `url`, `kind` (videos, shorts or streams),
`duration_seconds`, `approx_upload_date`.

Tell the user these limits when they matter to what they asked:

- Public videos only: nothing private, unlisted or members-only.
- `approx_upload_date` is worked out from "3 weeks ago" on the listing, so it
  is rough, and Shorts have neither a date nor a duration.
- A large channel takes a while: about 75 seconds for 5,900 videos.

## After running

Say where the file is and how many videos of each kind it holds. Do not paste
the list into the conversation unless asked; it can be thousands of lines.

If it fails after working before, YouTube has probably changed its pages:
`uv run` picks up the newest `yt-dlp` by itself; with pip, upgrade it
(`python -m pip install -U yt-dlp`) and run again.
