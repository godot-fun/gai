"""Test timeline, subtitle preservation and a real short CPU encode.

Run through default python from .dependency/manifest.json. Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/video-generate/scripts/test_generate.py
"""
import json
from PIL import Image
import subprocess
import sys
import tempfile
import unittest
import wave
from pathlib import Path

import generate as g


class GenerateTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.caption = self.root/"歌 词.srt"
        self.caption.write_text("1\n00:00:00,000 --> 00:00:00,110\n第一行\n第二行\n\n2\n00:00:00,110 --> 00:00:00,270\n第一行\n",encoding="utf-8-sig")
        self.wav = self.caption.with_suffix(".wav")
        with wave.open(str(self.wav),"wb") as out:
            out.setparams((1,2,48000,0,"NONE","silent"))
            out.writeframes(bytes(2*14013))

    def test_required_inputs_in_all_modes(self):
        dest = self.root/"out"
        inputs = {"--audio": self.wav, "--srt": self.caption, "--title": "用户指定的标题"}
        for mode in ([], ["--plan"], ["--covers-only"], ["--no-covers"]):
            for missing in inputs:
                supplied = [arg for key,value in inputs.items() if key != missing for arg in (key,value)]
                with self.subTest(mode=mode, missing=missing):
                    result = subprocess.run([sys.executable, g.__file__, *mode, *supplied, "-o", dest], capture_output=True)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn(missing.encode(), result.stderr.splitlines()[-1])
                    self.assertFalse(dest.exists())

    def test_invalid_titles_stop_before_reading_assets(self):
        dest = self.root/"out"
        command = [sys.executable,g.__file__,"--audio",self.wav,"--srt",self.caption,
                   "--title-ass",self.root/"missing.ass","--plan","-o",dest]
        for title in (None,"","  \t　","第一行\n第二行","标题\r"):
            with self.subTest(title=title):
                args = [] if title is None else ["--title",title]
                result = subprocess.run(command+args,capture_output=True)
                self.assertEqual(result.returncode,2)
                self.assertIn(b"--title",result.stderr.splitlines()[-1].split())
                self.assertFalse(result.stdout)
                self.assertFalse(dest.exists())

    def test_authoritative_text_and_boundaries(self):
        cues = g.read_srt(self.caption, 14000)
        self.assertEqual(cues,[(0,110,"第一行\n第二行"),(110,270,"第一行")])
        with self.assertRaises(ValueError):
            g.read_srt(self.caption,10000)
        self.assertNotIn(r"{\pos",g.literal(r"{\pos(20,20)}"))
        for n in range(1,361):
            seconds = float(g.ass_time(n).split(":")[-1]) + 60*(n//3600)
            self.assertTrue((n-1)/60 < seconds <= n/60+.000001)

    def test_contiguous_shots(self):
        clip = self.root/"c.mp4"
        clip.touch()
        shots = g.schedule([clip], [(4000,6500,"a"),(26003,27000,"b")], 1787, intro=clip,outro=clip)
        self.assertEqual(shots[0][:2],(0,180))
        self.assertEqual(sum(x[1] for x in shots),1787)
        self.assertEqual(shots[-1][0]+shots[-1][1],1787)
        self.assertTrue(all(a[0]+a[1]==b[0] for a,b in zip(shots,shots[1:])))
        plan = self.root/"timeline.json"
        plan.write_text(json.dumps([{"start":1,"file":"c.mp4"}]))
        with self.assertRaises(ValueError):
            g.schedule([],[],120,plan)

    def test_custom_opening_and_closing(self):
        path = self.root/"titles.ass"
        layer = g.Titles()
        layer.add(0,300,g.URL,r"{\an4\pos(140,680)}")
        layer.save(path)
        with self.assertRaisesRegex(ValueError,"both ends"):
            g.title_layer(path,g.URL,1800)
        layer.add(1500,1800,g.URL,r"{\an6\pos(1600,580)}")
        layer.save(path)
        with self.assertRaisesRegex(ValueError,"outside"):
            g.title_layer(path,g.URL,1200)
        titles = g.title_layer(path,g.URL,1800)
        g.overlay(None,[(6000,7000,"歌词")],1800,self.root,False,None,titles)
        film = (self.root/"film.ass").read_text("utf-8-sig")
        self.assertEqual(film.count(g.URL),2)
        self.assertEqual(film.count("Dialogue:"),3)
        self.assertIn("0:00:06.00,0:00:07.00,Main,,0,0,0,,歌词",film)

    def test_replay_and_cover_only(self):
        g.FF = g.resolve_ffmpeg(Path(__file__))
        g.PROBE = g.resolve_ffprobe(g.FF)
        clip = self.root/"example.mp4"
        g.run("-f","lavfi","-i","color=navy:s=320x180:r=30","-frames:v",4,"-c:v","libx264",clip)
        plan = self.root/"timeline.json"
        plan.write_text(json.dumps({"shots":[{"start":0,"file":clip.name},{"start":.5,"file":clip.name}]}))
        self.assertEqual(g.schedule([],[],60,plan),[(0,30,clip.resolve()),(30,30,clip.resolve())])
        dest = self.root/"covers-only"
        subprocess.run([sys.executable,g.__file__,"--audio",self.wav,"--srt",self.caption,"--covers-only","--title","横版封面长标题居中裁切安全区测试","--version","v0.3.0","--clips",self.root,
                        "--output",dest],check=True)
        self.assertFalse(any((dest/"covers").glob("*.png")))
        files = list((dest/"covers").glob("*.jpg"))
        self.assertEqual(len(files),6)
        self.assertFalse((dest/"release.mp4").exists())
        for file in files:
            self.assertTrue(file.with_suffix(".ass").is_file())
            with Image.open(file) as image:
                self.assertEqual(image.format,"JPEG")
                if file.stem.endswith("-9x16"):
                    self.assertTrue(file.name.startswith("竖版-"))
                    self.assertEqual(image.size,(2160,3840))
                    continue
                self.assertTrue(file.name.startswith("横版-"))
                self.assertTrue(file.stem.endswith("-16x9"))
                self.assertEqual(image.size,(3840,2160))
                # The navy background isolates the rendered text by brightness.
                box = image.convert("L").point(lambda p: 255 if p>105 else 0).getbbox()
                self.assertIsNotNone(box)
                left,_,right,_ = box
                self.assertGreaterEqual(left,480)
                self.assertLessEqual(right,3360)
                if file.stem.startswith("横版-Aurora-"):
                    self.assertLess(abs(right-3120),60)
                else:
                    self.assertLess(abs(left-720),60)

    def test_removed_ratios(self):
        for ratio in ("4:3","3:4"):
            result = subprocess.run([sys.executable,g.__file__,"--audio",self.wav,"--srt",self.caption,
                                     "--title","测试标题","--covers-only","--ratios",ratio,"--plan"],capture_output=True)
            self.assertEqual(result.returncode,2)
            self.assertIn(b"invalid choice",result.stderr)

    def test_local_render_and_no_overwrite(self):
        g.FF = g.resolve_ffmpeg(Path(g.__file__))
        g.PROBE = g.resolve_ffprobe(g.FF)
        wav = self.wav
        g.run("-f","lavfi","-i","color=navy:s=320x180:r=30","-frames:v",4,"-c:v","libx264",self.root/"test.mp4")
        dest = self.root/"export"
        title = "用户指定 · 第二版"
        command = [sys.executable,g.__file__,"--audio",wav,"--srt",self.caption,"--title",title,"--clips",self.root,"--encoder","cpu","--no-covers","-o",dest]
        subprocess.run(command,check=True)
        self.assertEqual(json.loads((dest/"timeline.json").read_text("utf-8"))["title"],title)
        self.assertIn(title,(dest/"film.ass").read_text("utf-8-sig"))
        self.assertEqual((dest/"lyrics.srt").read_bytes(),self.caption.read_bytes())
        self.assertEqual(len(g.probe(dest/"clean.mp4")["streams"]),1)
        result = g.probe(dest/"release.mp4")["streams"]
        self.assertEqual([s["duration_ts"] for s in result],[14013,14013])
        self.assertEqual(int(result[0]["nb_frames"]),18)
        self.assertNotEqual(subprocess.run(command,capture_output=True).returncode,0)
        self.assertEqual(wav.stat().st_size,44+2*14013)


if __name__=="__main__":
    unittest.main()
