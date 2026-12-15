#!/usr/bin/env python3
# /// script
# requires-python = ">=3.9"
# dependencies = ["yt-dlp"]
# ///
"""Save the name and URL of every public video of one YouTube channel to a CSV.

    uv run channel_videos.py --where                 # the folder lists are saved in, if one is chosen
    uv run channel_videos.py --set-dir ~/lists       # choose it, once per machine
    uv run channel_videos.py @SomeChannel
    uv run channel_videos.py https://www.youtube.com/@SomeChannel --only videos

The file is <date>_<channel_name>_video_names.csv, in the folder chosen with
--set-dir. That choice is kept in ~/.claude/youtube-channel-videos.json, and
with none made the script lists nothing: it stops and says to choose (exit 3).
--out-dir puts one run's file somewhere else without changing the choice. Only the channel's listing pages are read (yt-dlp, no
API key); no video is downloaded.
"""
from __future__ import annotations

import argparse
import csv
import datetime
import json
import re
import sys
import time
from pathlib import Path

WATCH = "https://www.youtube.com/watch?v={}"
KINDS = ("videos", "shorts", "streams")  # each is a tab of its own on a channel
TAB_RE = re.compile(
    r"/(videos|shorts|streams|featured|playlists|community|posts|about|live|podcasts|releases)/?$"
)
CHANNEL_ID_RE = re.compile(r"^UC[0-9A-Za-z_-]{22}$")
# One per machine, and not in the skill's own folder, which may be shared between machines.
CONFIG = Path.home() / ".claude" / "youtube-channel-videos.json"
NO_DIR = 3
NO_DIR_SAYS = f"""no folder has been chosen for the lists on this machine.
Ask the user where to save them, then run:  channel_videos.py --set-dir "<folder>"
(the choice is kept in {CONFIG})"""


def saved_dir() -> Path | None:
    try:
        value = json.loads(CONFIG.read_text(encoding="utf-8")).get("save_dir")
    except (OSError, ValueError, AttributeError):
        return None
    return Path(value) if isinstance(value, str) and value.strip() else None


def save_dir(folder: str) -> Path:
    path = Path(folder).expanduser().resolve()
    path.mkdir(parents=True, exist_ok=True)
    CONFIG.parent.mkdir(parents=True, exist_ok=True)
    CONFIG.write_text(json.dumps({"save_dir": str(path)}, indent=2) + "\n", encoding="utf-8")
    return path


def channel_base_url(arg: str) -> str:
    """A handle, channel id or channel URL as the channel's own URL, with no tab."""
    arg = arg.strip()
    if CHANNEL_ID_RE.match(arg):
        return f"https://www.youtube.com/channel/{arg}"
    if arg.startswith("@"):
        return f"https://www.youtube.com/{arg}"
    if not re.match(r"^https?://", arg):
        if "youtube.com" not in arg:  # a bare name is taken as a handle
            return f"https://www.youtube.com/@{arg}"
        arg = "https://" + arg
    arg = arg.split("?")[0].split("#")[0].rstrip("/")
    return TAB_RE.sub("", arg)


def file_name(channel: str, day: datetime.date) -> str:
    """2026-11-15_some_channel_video_names.csv: safe on Windows and macOS."""
    slug = re.sub(r"[^\w]+", "_", channel, flags=re.UNICODE).strip("_").lower() or "channel"
    return f"{day.isoformat()}_{slug[:80]}_video_names.csv"


def date_of(entry: dict) -> str:
    raw = entry.get("upload_date")
    if not raw and entry.get("timestamp"):
        raw = time.strftime("%Y%m%d", time.gmtime(entry["timestamp"]))
    return f"{raw[:4]}-{raw[4:6]}-{raw[6:8]}" if raw and len(raw) == 8 else ""


def list_channel(base: str, kinds: list[str], verbose: bool):
    """(channel name, rows). A channel with no Shorts or streams has no such tab: it is skipped."""
    try:
        import yt_dlp
    except ImportError:
        sys.exit("yt-dlp is not installed. Run this with `uv run`, or: python -m pip install -U yt-dlp")

    class Quiet:  # a failed tab is reported once, below
        def debug(self, msg): pass
        def warning(self, msg): pass
        def error(self, msg): pass

    opts = {
        "extract_flat": "in_playlist",  # the listing only: no request per video
        "skip_download": True,
        "quiet": not verbose,
        "no_warnings": not verbose,
        "extractor_retries": 3,
        "retries": 5,
        # A rough date from the listing's "3 weeks ago". The exact one costs a request per video.
        "extractor_args": {"youtubetab": {"approximate_date": [""]}},
    }
    if not verbose:
        opts["logger"] = Quiet()

    name, rows, seen = "", [], set()
    with yt_dlp.YoutubeDL(opts) as ydl:
        for kind in kinds:
            try:
                info = ydl.extract_info(f"{base}/{kind}", download=False) or {}
            except yt_dlp.utils.DownloadError as exc:
                print(f"  {kind}: none ({str(exc).splitlines()[0][:120]})", file=sys.stderr)
                continue
            name = name or info.get("channel") or info.get("uploader") or ""
            count = 0
            for e in info.get("entries") or []:
                if not e or not e.get("id") or e["id"] in seen:
                    continue
                seen.add(e["id"])
                count += 1
                rows.append({
                    "title": e.get("title") or "",
                    "url": WATCH.format(e["id"]),
                    "kind": kind,
                    "duration_seconds": int(e["duration"]) if e.get("duration") else "",
                    "approx_upload_date": date_of(e),
                })
            print(f"  {kind}: {count}", file=sys.stderr)
    return name, rows


def main() -> int:
    p = argparse.ArgumentParser(description="Save every public video of a YouTube channel to a CSV (names and URLs).")
    p.add_argument("channel", nargs="?", help="channel URL, @handle or UC... channel id")
    p.add_argument("--where", action="store_true", help="print the folder lists are saved in, and stop")
    p.add_argument("--set-dir", metavar="FOLDER", help="choose the folder lists are saved in, and stop")
    p.add_argument("--only", nargs="+", choices=KINDS, metavar="KIND",
                   help="which kinds to list: videos, shorts, streams (default: all three)")
    p.add_argument("--out-dir", help="folder for this run's CSV only (default: the one chosen with --set-dir)")
    p.add_argument("-v", "--verbose", action="store_true", help="show yt-dlp's own progress")
    a = p.parse_args()

    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

    if a.set_dir:
        print(save_dir(a.set_dir))
        return 0
    out_dir = Path(a.out_dir).expanduser() if a.out_dir else saved_dir()
    if out_dir is None:  # before anything is listed: there is nowhere to put it
        print(NO_DIR_SAYS, file=sys.stderr)
        return NO_DIR
    if a.where:
        print(out_dir)
        return 0
    if not a.channel:
        p.error("which channel? a URL, an @handle or a UC... id")

    base = channel_base_url(a.channel)
    began = time.time()
    print(f"listing {base}", file=sys.stderr)
    name, rows = list_channel(base, list(a.only or KINDS), a.verbose)
    if not rows:
        print("no videos found: is the channel URL or handle right?", file=sys.stderr)
        return 2

    out_dir.mkdir(parents=True, exist_ok=True)
    target = out_dir / file_name(name or base.rsplit("/", 1)[-1], datetime.date.today())
    # utf-8-sig, so Excel reads titles in any script correctly.
    with open(target, "w", newline="", encoding="utf-8-sig") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    print(f"{len(rows)} videos in {time.time() - began:.1f}s", file=sys.stderr)
    print(target.resolve())  # the one line on stdout: where the file is
    return 0


if __name__ == "__main__":
    sys.exit(main())
