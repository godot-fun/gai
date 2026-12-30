"""Check per-source publication records with isolated local files.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/test_history.py
"""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from history import HOSTS, history


class HistoryTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.source = Path(folder.name) / "视频 demo.mp4"
        self.source.write_bytes(b"master")
        self.path = self.source.with_name("视频 demo.mp4.publish.json")

    def test_round_trip(self):
        self.assertEqual(history(self.source)["records"], [])
        self.assertFalse(self.path.exists())
        for platform, hosts in HOSTS.items():
            args = dict(platform=platform, account="demo", community={"reddit": "r/demo", "v2ex": "create"}.get(platform, ""))
            if platform == "toutiao":
                args["edition"] = "article"
            self.assertTrue(history(self.source, "begin", **args)["allowed"])
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
            history(self.source, "record", **args, status="submitted", post_id="123")
            url = {
                "wechat_channels": "https://channels.weixin.qq.com/s/abc123",
                "kuaishou": "https://www.kuaishou.com/short-video/abc123",
                "toutiao": "https://www.toutiao.com/article/123/",
                "facebook": "https://www.facebook.com/demo/posts/pfbid123",
                "instagram": "https://www.instagram.com/stories/demo/123/",
                "threads": "https://www.threads.com/@demo/post/abc123",
                "linkedin": "https://www.linkedin.com/feed/update/urn:li:activity:123/",
                "weibo": "https://weibo.com/12345/Abc123",
                "v2ex": "https://www.v2ex.com/t/123456",
            }.get(platform, f"https://www.{hosts[0]}/explore/123")
            history(self.source, "record", **args, status="published", url=url)
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
            row = history(self.source)["records"][-1]
            self.assertEqual((row["url"], row["id"]), (url, "123"))
        self.assertEqual(len(history(self.source)["records"]), len(HOSTS))
        self.assertTrue(self.path.is_file())
        self.assertEqual(self.source.read_bytes(), b"master")
        self.source.unlink()
        self.assertEqual(len(history(self.source)["records"]), len(HOSTS))

    def test_youtube_shares(self):
        viewer = "https://www.youtube.com/watch?v=abcdefghijk"
        history(self.source, "record", "youtube", "channel", status="published", url=viewer)
        for platform, invalid in (
            ("instagram", ["https://www.instagram.com/demo/", "https://www.instagram.com/reel/abc/"]),
            ("facebook", ["https://business.facebook.com/demo/posts/123", "https://www.facebook.com/reel/123"]),
            ("linkedin", ["https://www.linkedin.com/in/demo/", "https://www.linkedin.com/feed/",
                          "https://www.linkedin.com/posts/demo_activity-123-abc?trackingId=secret"]),
            ("threads", ["https://www.threads.com/@demo", "https://www.threads.com/intent/post?text=demo",
                         "https://www.threads.com/@demo/post/abc?token=secret", "https://fake.threads.com/@demo/post/abc"]),
        ):
            args = dict(platform=platform, account="demo")
            self.assertTrue(history(self.source, "begin", **args)["allowed"])
            for url in [viewer, "https://youtu.be/abcdefghijk", *invalid]:
                with self.subTest(platform=platform, url=url), self.assertRaises(ValueError):
                    history(self.source, "record", **args, status="published", url=url)
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
            history(self.source, "record", **args, status="published", post_id="123")
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
        rows = history(self.source)["records"]
        self.assertEqual([row["url"] for row in rows], [viewer, "", "", "", ""])

    def test_linkedin_profile_and_page(self):
        url = "https://www.linkedin.com/posts/demo_activity-123-abc"
        history(self.source, "record", "linkedin", "in/demo", status="published", url=url)
        self.assertFalse(history(self.source, "begin", "linkedin", "in/demo")["allowed"])
        self.assertTrue(history(self.source, "begin", "linkedin", "company/demo")["allowed"])

    def test_weibo_share(self):
        viewer = "https://www.bilibili.com/video/BV1234567890/"
        history(self.source, "record", "bilibili", "author", status="published", url=viewer)
        self.assertTrue(history(self.source, "begin", "weibo", "12345")["allowed"])
        for url in (viewer, "https://youtu.be/example", "https://weibo.com/u/12345",
                    "https://weibo.com/12345/Abc?token=secret", "https://fake.weibo.com/12345/Abc"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                history(self.source, "record", "weibo", "12345", status="published", url=url)
        post = "https://m.weibo.cn/detail/1234567890"
        history(self.source, "record", "weibo", "12345", status="published", url=post)
        self.assertFalse(history(self.source, "begin", "weibo", "12345")["allowed"])
        self.assertEqual([row["url"] for row in history(self.source)["records"]], [viewer, post])

    def test_toutiao_pair(self):
        args = dict(platform="toutiao", account="demo")
        for edition in ("default", "video"):
            with self.assertRaises(ValueError):
                history(self.source, "begin", **args, edition=edition)
        history(self.source, "record", **args, status="published", post_id="legacy-video")
        for edition in ("article", "weitoutiao"):
            args["edition"] = edition
            self.assertTrue(history(self.source, "begin", **args)["allowed"])
            with self.assertRaises(ValueError):
                history(self.source, "record", **args, status="published", url="https://www.douyin.com/video/123")
            history(self.source, "record", **args, status="published", post_id=edition)
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
        self.assertEqual([r["id"] for r in history(self.source)["records"]], ["legacy-video", "article", "weitoutiao"])

    def test_reject_creator_links(self):
        for platform, url in (
            ("wechat_channels", "https://channels.weixin.qq.com/platform/post/list?token=secret"),
            ("wechat_channels", "https://channels.weixin.qq.com/platform/post/create"),
            ("kuaishou", "https://cp.kuaishou.com/article/publish/video"),
            ("toutiao", "https://mp.toutiao.com/profile_v4/manage/content/all"),
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                history(self.source, "record", platform, "demo", status="published", url=url)

    def test_xiaohongshu_notes(self):
        args = dict(platform="xiaohongshu", account="demo")
        for url in ("https://creator.xiaohongshu.com/publish/publish",
                    "https://www.xiaohongshu.com/user/profile/demo",
                    "https://www.xiaohongshu.com/explore/123?xsec_token=private"):
            with self.assertRaises(ValueError):
                history(self.source, "record", **args, status="published", url=url)
        for edition, note in [("default", "123"), ("image_post", "456")]:
            self.assertTrue(history(self.source, "begin", **args, edition=edition)["allowed"])
            history(self.source, "record", **args, edition=edition, status="published", post_id=note)
            self.assertFalse(history(self.source, "begin", **args, edition=edition)["allowed"])
        self.assertEqual([row["id"] for row in history(self.source)["records"]], ["123", "456"])

    def test_v2ex_topic(self):
        args = dict(platform="v2ex", account="demo", community="create")
        with self.assertRaises(ValueError):
            history(self.source, "begin", "v2ex", "demo")
        self.assertTrue(history(self.source, "begin", **args)["allowed"])
        for url in ("https://www.v2ex.com/go/create", "https://www.v2ex.com/new",
                    "https://www.v2ex.com/write", "https://www.v2ex.com/t/123456?p=1",
                    "https://www.bilibili.com/video/BV1234567890/"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                history(self.source, "record", **args, status="published", url=url)
        history(self.source, "record", **args, status="published", url="https://www.v2ex.com/t/123456")
        self.assertFalse(history(self.source, "begin", **args)["allowed"])
        self.assertTrue(history(self.source, "begin", "v2ex", "demo", "programmer")["allowed"])

    def test_scopes(self):
        for account, community in [("a", "demo"), ("b", "demo"), ("b", "other")]:
            self.assertTrue(history(self.source, "begin", "reddit", account, community)["allowed"])
        self.assertFalse(history(self.source, "begin", "reddit", "b", "r/DEMO")["allowed"])
        self.assertTrue(history(self.source, "begin", "reddit", "b", "demo", edition="part2")["allowed"])

    def test_recovery(self):
        history(self.source, "record", "x", "demo", status="failed")
        self.assertTrue(history(self.source, "begin", "x", "demo")["allowed"])
        with patch("history.os.replace", side_effect=OSError):
            with self.assertRaises(OSError):
                history(self.source, "record", "x", "demo", status="published", post_id="123")
        self.assertFalse(history(self.source, "begin", "x", "demo")["allowed"])
        self.path.write_text("broken")
        with self.assertRaises(ValueError):
            history(self.source, "begin", "x", "demo")
        self.assertEqual(self.path.read_text(), "broken")

    def test_protect_links(self):
        for url in ["", "https://studio.youtube.com/video/123", "https://youtube.com.invalid/watch?v=123"]:
            with self.assertRaises(ValueError):
                history(self.source, "record", "youtube", "demo", status="published", url=url)
        history(self.source, "record", "youtube", "demo", status="published", url="https://youtu.be/example")
        with self.assertRaises(ValueError):
            history(self.source, "record", "youtube", "demo", status="failed")
        with self.assertRaises(ValueError):
            history(self.source, "record", "youtube", "demo", status="published", url="https://youtu.be/other")


if __name__ == "__main__":
    unittest.main()
