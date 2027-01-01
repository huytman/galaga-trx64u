# Galaga for the TRX64 MultiCore

The Galaga arcade machine on a Commodore 64 Ultimate: Dar's Galaga machine (from the MiSTer core) as a large core for TRX64U-MultiCore, with an upright picture on HDMI, sound,
saved high scores, and keyboard, joystick and USB pad controls. State: experimental. It is played on a C64 Ultimate with the XC7A50T; the build for the XC7A100T has not been tried on a board.

## Install

1. You need a C64 Ultimate with TRX64U-MultiCore 0.4.0 or newer.
2. Copy `galaga.cor` to `/cores/` on the SD card or USB stick.
3. Make `galaga.rom` (next section) and copy it to `/cores/galaga/roms/`. Create the folders if they are not there.
4. Start Galaga from the host menu. The machine first runs its own start-up test for about 14 seconds.

```
/cores/galaga.cor
/cores/galaga/roms/galaga.rom
```

## ROM (not included)

No game ROM is in this repository or in the `.cor`. You make `galaga.rom` (43,008 bytes, the layout of the MiSTer MRA "Galaga (Midway, Set 1)") from your own MAME files.

You need:

| Your file | What it gives |
|---|---|
| `galaga.zip`, merged set | the game's programs and graphics (Midway, set 1) |
| `namco51.zip` | `51xx.bin`, the chip that reads coins and controls |
| `namco54.zip` | `54xx.bin`, the chip that makes the explosion sounds |

If your sets are not merged, give `galagamw.zip` as well as `galaga.zip`. Files are found by their checksums, so it does not matter what the zips and the files in them are called.

With [Python 3](https://www.python.org/downloads/) installed, download [`romtool/make_galaga_rom.py`](romtool/make_galaga_rom.py), put it in one folder with the zips and run this there:

```sh
python3 make_galaga_rom.py galaga.zip namco51.zip namco54.zip
```

On Windows type `py` in place of `python3`. This line means the file is right:

```
make_galaga_rom: galaga.rom, 43008 bytes, MD5 3b0a45f542babfaa58e4298cab488fb6 (matches the MRA)
```

If something is missing, the script names the files and the zips they are usually in, and writes nothing. Add those zips to the command and run it again.
Other versions of Galaga, such as Namco's, are not supported. Please do not ask for ROMs here.

## Play

5 is coin, 1 or 2 starts, `,` and `.` move, Space fires. A C64 joystick moves and fires (coin and start stay on the keyboard); a USB gamepad does all of it: Select is coin, Start starts. All controls, the high scores and how the core works: [cores/galaga/README.md](cores/galaga/README.md).

## Licences

- What was written for this project, and the files from TRX64U-MultiCore, its SDK and the example core: GPL-3.0-or-later ([LICENSE](LICENSE)), unless a file or its folder says otherwise.
- Dar's files in `cores/galaga/rtl/src/` keep Dar's own terms: educational use only, no redistribution with ROMs. The other files there keep the terms in their headers.
  Every file, its source and its changes are in [cores/galaga/rtl/NOTICE](cores/galaga/rtl/NOTICE).
- The imported parts in `blocks/` carry their own notices.

Galaga is a trademark of its owner. This project is not connected with or endorsed by Bandai Namco.

# For developers

The repository was made with `trx64mc-cli init` (profile standard) and builds for both FPGAs of the board. Nothing here reads core-example or any other checkout.

| Path | What it is |
|---|---|
| `cores/galaga/` | the core: `core.toml` (build and package settings), `layer2_galaga.v`, `rtl/`, `app/` |
| `cores/galaga/stage.toml` | where the large-core build stages each input file (`[files]`: stage path = file of this repository) |
| `blocks/<group>/<name>/` | the kit components you imported (kit `kit-0.2.0`), with their notices; only the files `stage.toml` lists are built |
| `tools/`, `vivado/` | the build scripts and the recipe of your Vivado image (`repo/stage`, `repo/tools`) |
| `ci/`, `.github/workflows/`, `runners/`, `docs/upstream/` | the release pipeline and its pages (`repo/pipeline`): [pipeline.md](docs/upstream/pipeline.md) |
| `sdk.pin` | the exact App SDK release (`sdk-0.10.0`) |
| `trx64.toml` | repository settings (`[vivado]` host and image, `[registry]`) |
| `trx64.sources.toml` | where imported files came from (pristine sha256); only `trx64mc-cli update` reads it, the build never does |
| `trx64.answers.toml` | the answers this project was made from; `trx64mc-cli init --answers trx64.answers.toml --non-interactive --store STORE DIR` makes it again |
| `tests/` | the project's own checks (`trx64mc-cli test`) |

## Local commands

```sh
git add -A && git commit -m "Initial project"   # your first commit; the lint, the bitstream key and managed updates read git
trx64mc-cli doctor                               # tools, caches, the pinned SDK's requirements, wiring, paths; changes nothing
trx64mc-cli lint && trx64mc-cli test             # ci/lint.sh tree, ci/lint.sh core:galaga and tests/; the first run fetches the SDK of sdk.pin
trx64mc-cli build                                # tools/build_local.sh galaga: Vivado in your vivado-env image, then the .cor, once per FPGA
bash tools/build_local.sh galaga --part t50   # one of them; --part t100 the other
trx64mc-cli package                              # the .cor again from the bitstreams in build/
trx64mc-cli outdated                             # newer scripts, kit and SDK; trx64mc-cli update merges them, your changes stay
```

The build needs Linux on x86-64 with docker and your own Vivado image: [build-local.md](docs/upstream/build-local.md). `bash tools/build_core.sh galaga --stage-only` previews
what Vivado gets, without Vivado. The files are `build/galaga/galaga.cor` for the XC7A50T and `build/galaga/galaga_100T.cor` for the XC7A100T; on the card both are `galaga.cor`.
Not interested in the second board? Take the line `parts` out of `cores/galaga/core.toml`.

Only the files `stage.toml` lists (and the core's own files `core.toml` names) are built. The other files of an imported component, its
variants for example, are there for reference: editing one has no effect until a row of `stage.toml` maps it.

Building works before the first commit. `update` needs a git checkout with a committed HEAD and no uncommitted change.

## Troubleshooting

- `no SDK`: the SDK of `sdk.pin` is not in `.sdk/` yet: `python3 tools/sdk_pin.py --fetch` once with the network (or put its tarball into `.sdk/` yourself).
- `build_local: no image`: build your Vivado image first (`trx64mc-cli setup vivado --dry-run` lists the steps).
- `timing failed`: see `build/galaga/out/timing.rpt` and `vivado.log`.
- The SD block is `sd-slow` (byte block, no `sd_pins.xdc`). To read large files faster take `sd-fast` (+600 LUT): see the README of `blocks/host-platform/sd-fast`
  (`add host-platform/sd-fast` with the bindings listed there, `remove host-platform/sd-slow --confirm-unreferenced`, the stage rows). If timing then fails on the SD pins or the core does not fit,
  go back to `sd-slow` the same way: nothing else changes.
- A file `tests/test_project.py` (test_source_history, `trx64mc-cli test`) reports missing from `trx64.sources.toml`: restore it from
  git, or stop tracking it with `trx64mc-cli detach ID`.

## Set up the pipeline

Push the project to a repository of your own on GitHub, and the pipeline runs: it checks every push, and it makes a release when a bitstream is there. Until you choose where Vivado runs, no bitstream
is built on GitHub and a run is red with the message what to do. Choose one, in `trx64.toml` `[vivado] host`:

1. **`none`: you build at home.** `GITHUB_TOKEN=$(gh auth token) bash tools/build_local.sh galaga --publish` builds and puts the bitstreams into your releases; the pipeline takes them from there. Costs nothing.
2. **`ephemeral`: a rented server per build.** You need an account at Hetzner Cloud and a GitHub App of your own for this one repository. The steps, the secrets (`HCLOUD_TOKEN`, `EPH_APP_KEY`) and the variable
   (`EPH_APP_ID`) are in [runner-ephemeral.md](docs/upstream/runner-ephemeral.md). You pay the server's minutes; two FPGAs take about twice as long as one.
3. **`local`: your own Linux machine as a runner.** [runner-local.md](docs/upstream/runner-local.md). Costs nothing but the machine's time.

For 2 and 3 first make an environment `vivado` in the repository's settings, with yourself as required reviewer: GitHub asks you before a build starts. **Without that rule nobody is asked.** Your own
pushes go through without the question once your numeric GitHub id is in `[vivado] approvers`.

A tag `v0.1.0` makes a release with both `.cor` files. To list it in the TRX64 MultiCore registry, so that the host menu offers your core: `trx64mc-cli setup-publish`, once per repository
([registry.md](docs/upstream/registry.md)). Publishing is off until then.

## For coding agents

Work in this repository only. Run `trx64mc-cli doctor --json` first and follow its `next_steps`; a FAILED `build` check means
the core cannot be built. Build inputs are `cores/galaga/core.toml`,
`cores/galaga/stage.toml` and the files they name. Never edit `trx64.sources.toml` or `sdk.pin` by hand (`trx64mc-cli update` owns
them). Do not commit, push or create remote repositories unless the developer asks. Commands print JSON with `--json`
(`status`, `checks`, `next_steps`; exit 0 ok or notice, 1 failed, 2 invalid input).
