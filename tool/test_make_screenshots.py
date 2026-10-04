import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from PIL import Image, ImageDraw, ImageFont, UnidentifiedImageError

from tool import make_screenshots as screenshots


class MakeScreenshotsTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "source"
        self.output = self.root / "output"
        self.source.mkdir()
        self.output.mkdir()
        for name, _, _ in screenshots.SHOTS:
            (self.source / name).write_bytes(b"invalid image fixture")
        for i in range(1, 9):
            (self.output / f"{i:02d}.png").write_bytes(f"old {i}".encode())
        self.before = self.snapshot()
        self.args = ["--source-dir", str(self.source), "--output-dir", str(self.output)]

    def snapshot(self):
        return {path.name: path.read_bytes() for path in self.output.iterdir()}

    def test_missing_inputs_leave_output_untouched(self):
        (self.source / "directory.png").unlink()
        (self.source / "tarot.png").unlink()
        # A directory with the required name is not a valid input file either.
        (self.source / "tarot.png").mkdir()
        with patch.object(screenshots, "compose") as compose:
            with self.assertRaises(FileNotFoundError) as error:
                screenshots.main(self.args)
        self.assertIn("directory.png", str(error.exception))
        self.assertIn("tarot.png", str(error.exception))
        compose.assert_not_called()
        self.assertEqual(self.snapshot(), self.before)

    def test_late_invalid_source_leaves_output_untouched(self):
        image = Mock()
        real_compose = screenshots.compose

        def render(path, title, subtitle, **options):
            if Path(path).name == "tarot.png":
                return real_compose(path, title, subtitle, **options)
            return image

        with patch.object(screenshots, "compose", side_effect=render) as compose:
            with self.assertRaises(UnidentifiedImageError):
                screenshots.main(self.args)
        self.assertEqual(compose.call_count, 8)
        image.save.assert_not_called()
        self.assertEqual(self.snapshot(), self.before)

    def test_late_render_failure_leaves_output_untouched(self):
        image = Mock()
        with patch.object(
            screenshots, "compose", side_effect=[image] * 7 + [OSError("font failed")]
        ):
            with self.assertRaisesRegex(OSError, "font failed"):
                screenshots.main(self.args)
        image.save.assert_not_called()
        self.assertEqual(self.snapshot(), self.before)

    def test_default_paths_render_all_before_saving(self):
        image = Mock(size=(screenshots.W, screenshots.H))
        with patch.object(screenshots, "SRC", str(self.source)), patch.object(
            screenshots, "OUT", str(self.output)
        ), patch.object(screenshots, "compose", return_value=image) as compose, patch(
            "builtins.print"
        ):
            image.save.side_effect = lambda path: self.assertEqual(compose.call_count, 8)
            screenshots.main([])
        self.assertEqual(image.save.call_count, 8)
        self.assertEqual(Path(compose.call_args_list[0].args[0]).name, "directory.png")
        self.assertEqual(
            [Path(call.args[0]).name for call in image.save.call_args_list],
            [f"{i:02d}.png" for i in range(1, 9)],
        )

    def test_source_must_be_taller_than_crop_bars(self):
        path = self.source / "short.png"
        for height in (screenshots.CROP_TOP + screenshots.CROP_BOTTOM, 1):
            with self.subTest(height=height):
                with Image.new("RGB", (20, height)) as image:
                    image.save(path)
                with self.assertRaisesRegex(ValueError, "source height .* crop bars"):
                    screenshots.compose(path, "", "")

    def test_zero_crop_preserves_widget_header_and_bottom(self):
        path = self.source / "widget.png"
        with Image.new("RGB", (1080, 800), "white") as image:
            image.paste("red", (0, 0, 1080, 1))
            image.paste("blue", (0, 799, 1080, 800))
            image.save(path)
        with screenshots.compose(path, "Title", "Subtitle", crop_top=0, crop_bottom=0) as result:
            self.assertEqual(result.getpixel((540, screenshots.CAP_H)), (255, 0, 0))
            self.assertEqual(result.getpixel((540, screenshots.CAP_H + 799)), (0, 0, 255))

    def test_crop_cli_is_forwarded_and_negative_values_fail_before_writes(self):
        image = Mock(size=(screenshots.W, screenshots.H))
        with patch.object(screenshots, "compose", return_value=image) as compose, patch("builtins.print"):
            screenshots.main(self.args + ["--crop-top", "0", "--crop-bottom", "0"])
        self.assertEqual(compose.call_count, 8)
        self.assertEqual(
            compose.call_args.kwargs,
            {"mascot": "daon_celebrate", "crop_top": 0, "crop_bottom": 0},
        )
        with patch.object(screenshots, "compose") as compose, patch("sys.stderr"):
            with self.assertRaises(SystemExit):
                screenshots.main(self.args + ["--crop-top", "-1"])
        compose.assert_not_called()
        self.assertEqual(self.snapshot(), self.before)

    def test_every_shot_has_a_mascot_and_mascot_captions_fit(self):
        with Image.new("RGB", (screenshots.W, screenshots.H)) as image:
            draw = ImageDraw.Draw(image)
            title_font = ImageFont.truetype(screenshots.FONT_BOLD, screenshots.TITLE_SIZE)
            subtitle_font = ImageFont.truetype(screenshots.FONT_REG, screenshots.SUB_SIZE)
            for name, title, subtitle in screenshots.SHOTS:
                with self.subTest(name=name):
                    figure = screenshots.mascot_image(screenshots.MASCOTS[name])
                    self.assertEqual(figure.height, screenshots.MASCOT_H)
                    max_w = screenshots.W - screenshots.text_left(figure) - screenshots.MARGIN
                    lines = screenshots.wrap(draw, title, title_font, max_w)
                    subs = screenshots.wrap(draw, subtitle, subtitle_font, max_w)
                    self.assertLessEqual(len(lines), 2)
                    self.assertLessEqual(len(subs), 2)
                    for line in lines:
                        self.assertLessEqual(draw.textlength(line, font=title_font), max_w)
                    for line in subs:
                        self.assertLessEqual(draw.textlength(line, font=subtitle_font), max_w)
                    block = len(lines) * screenshots.TITLE_LINE + 18 + len(subs) * screenshots.SUB_LINE
                    self.assertLess(block, screenshots.CAP_H - 40)
        self.assertEqual(set(screenshots.MASCOTS), {name for name, _, _ in screenshots.SHOTS})

    def test_mascot_caption_keeps_the_app_screen_intact(self):
        path = self.source / "widget.png"
        with Image.new("RGB", (1080, 800), "white") as image:
            image.paste("red", (0, 0, 1080, 1))
            image.save(path)
        with screenshots.compose(
            path, "Title", "Subtitle", mascot="daon_wave", crop_top=0, crop_bottom=0
        ) as result:
            self.assertEqual(result.getpixel((540, screenshots.CAP_H)), (255, 0, 0))
            # The figure stands in the caption band, left of the text.
            figure = result.crop((screenshots.MARGIN, 0, screenshots.MARGIN + 120, screenshots.CAP_H))
            self.assertNotEqual(figure.getcolors(1), [(figure.width * figure.height, screenshots.INK)])

    def test_wide_source_fits_without_clipping(self):
        path = self.source / "wide.png"
        crop_height = 300
        with Image.new(
            "RGB",
            (2160, screenshots.CROP_TOP + crop_height + screenshots.CROP_BOTTOM),
            "white",
        ) as image:
            top = screenshots.CROP_TOP
            bottom = top + crop_height
            image.paste("red", (0, top, 100, bottom))
            image.paste("blue", (2060, top, 2160, bottom))
            image.save(path)

        with screenshots.compose(path, "Test title", "Test subtitle") as result:
            self.assertEqual(result.size, (1080, 1920))
            short, long = sorted(result.size)
            self.assertGreaterEqual(short, 320)
            self.assertLessEqual(long, 3840)
            self.assertLessEqual(long, 2 * short)
            self.assertEqual(short * 16, long * 9)
            self.assertLessEqual(screenshots.CAP_H, result.height * 0.2)
            # Both side markers survive, including at the top and bottom.
            for y in (screenshots.CAP_H, screenshots.CAP_H + 149):
                self.assertEqual(result.getpixel((0, y)), (255, 0, 0))
                self.assertEqual(result.getpixel((1079, y)), (0, 0, 255))
            self.assertEqual(result.getpixel((540, screenshots.CAP_H + 150)), screenshots.INK)


if __name__ == "__main__":
    unittest.main()
