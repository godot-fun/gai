"""Read and update a publication ledger beside the original video or standalone article.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/history.py list --source path/to/final.mp4
"""

import argparse
import json
import os
import re
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.output_utils import configure_utf8_stdio

HOSTS = {
    "youtube": ("youtube.com", "youtu.be"),
    "bilibili": ("bilibili.com", "b23.tv"),
    "douyin": ("douyin.com",),
    "wechat_channels": ("channels.weixin.qq.com",),
    "kuaishou": ("kuaishou.com",),
    "toutiao": ("toutiao.com",),
    "tiktok": ("tiktok.com",),
    "xiaohongshu": ("xiaohongshu.com",),
    "zhihu": ("zhihu.com",),
    "reddit": ("reddit.com", "redd.it"),
    "x": ("x.com", "twitter.com"),
    "instagram": ("instagram.com",),
    "facebook": ("facebook.com",),
    "threads": ("threads.com", "threads.net"),
    "linkedin": ("linkedin.com",),
    "weibo": ("weibo.com", "weibo.cn"),
    "v2ex": ("v2ex.com",),
}
STATES = ("unknown", "submitted", "processing", "scheduled", "published", "failed")


def validate_url(platform, url):
    parts = urlsplit(url)
    host = parts.hostname or ""
    if (parts.scheme != "https" or parts.username is not None or not parts.path.strip("/")
            or host in ("studio.youtube.com", "member.bilibili.com", "creator.douyin.com",
                        "cp.kuaishou.com", "mp.toutiao.com")
            or not any(host == domain or host.endswith("." + domain) for domain in HOSTS[platform])):
        raise ValueError("Expected an HTTPS viewer permalink for the selected platform")
    if platform == "weibo":
        desktop = host in ("weibo.com", "www.weibo.com") and re.fullmatch(r"/[0-9]+/[A-Za-z0-9]+/?", parts.path)
        mobile = host == "m.weibo.cn" and re.fullmatch(r"/(?:detail|status)/[0-9]+/?", parts.path)
        if not (desktop or mobile) or parts.query or parts.fragment:
            raise ValueError("Use a clean Weibo post permalink or supply the verified Weibo post ID alone")
    if platform == "linkedin" and (
            host not in ("www.linkedin.com", "linkedin.com")
            or not re.fullmatch(r"/(?:feed/update/urn:li:(?:activity|share|ugcPost):[0-9]+|posts/[^/\s]+)/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean LinkedIn post permalink or supply the verified LinkedIn post ID alone")
    if platform == "threads" and (
            host not in ("www.threads.com", "threads.com", "www.threads.net", "threads.net")
            or not re.fullmatch(r"/@[A-Za-z0-9._]+/post/[A-Za-z0-9_-]+/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean Threads post permalink or supply the verified post ID alone")
    if platform == "instagram" and (
            host not in ("www.instagram.com", "instagram.com")
            or not re.fullmatch(r"/stories/[A-Za-z0-9._]+/[0-9]+/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean Instagram Story permalink or supply the verified Story ID alone")
    if platform == "facebook" and (
            host not in ("www.facebook.com", "facebook.com", "m.facebook.com")
            or not re.fullmatch(r"/[A-Za-z0-9._-]+/posts/[A-Za-z0-9_-]+/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean Facebook /<profile>/posts/<post> permalink or supply the verified post ID alone")
    if platform == "wechat_channels" and (
            host != "channels.weixin.qq.com" or not re.fullmatch(r"/s/[\w-]+/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean Channels viewer post URL or supply the verified video ID alone")
    if platform == "xiaohongshu" and (
            host not in ("www.xiaohongshu.com", "xiaohongshu.com")
            or not re.fullmatch(r"/(?:explore|discovery/item)/[a-zA-Z0-9_-]+/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean Xiaohongshu note permalink or supply the verified note ID alone")
    if platform == "v2ex" and (
            host not in ("www.v2ex.com", "v2ex.com")
            or not re.fullmatch(r"/t/[0-9]+/?", parts.path)
            or parts.query or parts.fragment):
        raise ValueError("Use a clean V2EX topic permalink or supply the verified topic ID alone")


def save(path, data):
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as handle:
            temporary = Path(handle.name)
            json.dump(data, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def history(source, action="list", platform="", account="", community="", status="", url="", post_id="", edition="default"):
    source = source.expanduser().resolve()
    path = source.with_name(source.name + ".publish.json")
    if path.is_symlink():
        raise ValueError("Expected a regular history file")
    if not source.is_file() and not path.exists():
        raise ValueError("No source or history at this path")

    # Serialize writers across processes. Readers see either complete version via os.replace.
    if action == "list":
        return read_history(path)
    lock = path.with_suffix(".json.lock")
    flags = os.O_CREAT | os.O_EXCL | os.O_WRONLY | getattr(os, "O_TEMPORARY", 0)
    with os.fdopen(os.open(lock, flags, 0o600), "w"):
        try:
            data = read_history(path)
            account = account.strip().lstrip("@")
            community = community.strip().lower().strip("/").removeprefix("r/").removeprefix("go/")
            if not account or platform not in HOSTS or not edition.strip():
                raise ValueError("Specify platform, account and a non-empty edition")
            if (platform in ("reddit", "v2ex")) != bool(community):
                raise ValueError("Specify --community only and always for Reddit and V2EX")
            key = dict(platform=platform, account=account, community=community, edition=edition)
            entry = next((row for row in data["records"] if all(row[k] == v for k, v in key.items())), None)
            if action == "begin":
                if platform == "toutiao" and edition not in ("article", "weitoutiao"):
                    raise ValueError("Toutiao requires --edition article or --edition weitoutiao")
                if status or url or post_id:
                    raise ValueError("Use record to supply the observed outcome")
                if entry and entry["status"] != "failed":
                    return dict(allowed=False, existing=entry, path=str(path))
                status = "unknown"
            elif action != "record" or status not in STATES:
                raise ValueError("Supply the observed --status")
            if url:
                validate_url(platform, url)
            if entry and entry["status"] != "failed":
                if entry["status"] == "published" and status != "published":
                    raise ValueError("Cannot downgrade a published record")
                if (url and entry["url"] and url != entry["url"]) or (post_id and entry["id"] and post_id != entry["id"]):
                    raise ValueError("Conflicting permalink or ID. Check the existing post")
                url = url or entry["url"]
                post_id = post_id or entry["id"]
            if status == "published" and not (url or post_id):
                raise ValueError("Published records need a verified permalink or ID")
            if entry is None:
                entry = key.copy()
                data["records"].append(entry)
            entry.update(status=status, url=url, id=post_id, updated_at=datetime.now(timezone.utc).isoformat())
            save(path, data)
            return dict(allowed=action == "begin", record=entry, path=str(path))
        finally:
            if os.name != "nt":
                lock.unlink()


def read_history(path):
    data = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {"version": 1, "records": []}
    if not isinstance(data, dict) or data.get("version") != 1 or not isinstance(data.get("records"), list):
        raise ValueError("Unrecognized publication history")
    for row in data["records"]:
        if not isinstance(row, dict) or not all(isinstance(row.get(k), str) for k in
                ("platform", "account", "community", "edition", "status", "url", "id")):
            raise ValueError("Invalid publication record")
        if row["platform"] not in HOSTS or row["status"] not in STATES:
            raise ValueError("Unknown platform or status")
        if row["url"]:
            validate_url(row["platform"], row["url"])
    return data


def main():
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["list", "begin", "record"])
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--platform", choices=HOSTS)
    parser.add_argument("--account", default="")
    parser.add_argument("--community", default="")
    parser.add_argument("--edition", default="default")
    parser.add_argument("--status", choices=STATES)
    parser.add_argument("--url", default="")
    parser.add_argument("--id", dest="post_id", default="")
    try:
        print(json.dumps(history(**vars(parser.parse_args())), ensure_ascii=False))
    except (OSError, ValueError) as exc:
        print(exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
