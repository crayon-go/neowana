# Map Golden Baselines

`inyeon_map_view_test.dart` uses exact pixel comparisons against the host OS
directory. The test explicitly loads the bundled Pretendard and MaterialIcons
fonts, but macOS and Linux still rasterize text differently.

- `macos/`: Flutter 3.47.0 local baselines. Regenerated on 2026-09-25 when
  Inyeon moved from the light palette to the app's shared dark palette, and on
  2026-09-27 when the numbered circle diagram became the give-and-take map,
  and again that day for the living map and constellation layout, and once
  more when the constellation became the only layout (with direction
  dividers), and when it stopped mapping score to distance.
- `linux/`: Flutter 3.47.0 on the Ubuntu 24.04 GitHub runner. **Frozen since
  2026-10-13, when GitHub CI was removed** — only `macos/` is kept current. If
  Linux runs come back, regenerate these first.
- Other host operating systems have no approved baselines yet; missing files
  fail rather than silently skipping the image checks.

The initial Linux images were inspected from the `testImage`/diff output of
[CI run 35673830852](https://github.com/crayon-go/neowana/actions/runs/35673830852)
at commit `3a48ad7`. The widget code was unchanged: the observed differences
were in text/icon rendering, not layout or content. Only the five actual
fixture screenshots are baselines; failure overlays are not committed.
They were replaced the same way on 2026-09-25 for the dark palette change,
from CI run 36120882073 at commit `1a4427a`, and on 2026-09-27 for the
give-and-take map redesign, from CI run 36305808592 at commit `3aa9f1b`.
The living-map change (still frames with motion off) replaced the five page
images from CI run 36310077494 at commit `26a5bfa`. It also added four
`inyeon_graph_*` map-only images. Those were first committed as macOS
placeholders so CI would emit Linux output, then replaced from CI run
36310415187 at commit `1d9ffc9`.
When the give-and-take layout and the style toggle were removed, the two
remaining graph images were renamed to `inyeon_graph_{5,14}.png`. Those and
the three `inyeon_map_{0,5,14}` page images were replaced from CI run
36315594282 at commit `1e8dcc0`. The same five were replaced again when the
constellation stopped mapping score to distance, from CI run 36375546550 at
commit `3c91880`.

The sky-layers change (day-tone sky, direction moods, reveal, neighbour-box
avoidance) replaced the same five images. macOS files were regenerated locally;
the Linux files are the `testImage` outputs of CI run 36825641383 at commit
`e18c371`. Sky pictures are switched off in tests (`SkyImages.enabled`), so
the baselines show the painted layers only.

Run on the corresponding host:

```sh
flutter test --no-pub test/inyeon_map_view_test.dart
```

For an intentional visual change, generate candidate images locally on that
host, inspect the diff, then rerun without the update flag:

```sh
flutter test --no-pub --update-goldens test/inyeon_map_view_test.dart
flutter test --no-pub test/inyeon_map_view_test.dart
```

CI never updates expected images automatically and has no pixel-difference
tolerance. Failed comparisons are available in the `golden-failures-linux`
artifact for seven days. These are synthetic fixture screens, not user data.
