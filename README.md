# MoReader

MoReader is a small, local-first RSS reader built as an external-consumer spike for MoUI 0.11.2. Its purpose is to prove that a project created with `moui new` can move through development, inspection, packaging, and validation without cloning MoUI or copying its repository scripts.

This is intentionally an MVP, not a polished RSS client. It performs no feed fetching, subscription refresh, or push work and has no HTTP client dependency.

## MVP scope

- Import local OPML files by entering a path and activating **Import OPML**.
- Read embedded local JSON/XML fixtures offline; the native/dev path also loads `fixtures/sample_feed.json`.
- Browse articles in a virtualized list and open Markdown-rendered article details.
- Filter article titles with MoUI's `searchbar`.
- Toggle light/dark themes and switch the interface between `en-US` and `zh-CN`.
- Persist opened article IDs to `moreader-read-state.txt` through MoUI file services.

Imported `xmlUrl` values are retained only as metadata. They are never requested.

## Project layout

| Path | Purpose |
| --- | --- |
| `app/` | Reducer, OPML/JSON/read-state parsing, view, i18n catalog, and tests |
| `linux_skia/` | Native Skia host using real local file services |
| `web_wasm/` | Static WebGPU/Wasm-GC host and route/async-file hooks |
| `fixtures/` | Sample OPML and offline article JSON |
| `docs/evidence/` | Raw agent, packaging, build, and visual evidence |
| `docs/spike-report.md` | Chain status, friction inventory, and acceptance results |
| `.moui/dev.mjs` | Generated scaffold dev runner, proven byte-identical to fresh `moui new` output |

`moui.project.json` declares module `moui-mbt/moreader`, id `moreader`, title `MoReader`, renderer `skia`, and platforms `web` and `linux`. Runtime dependencies are pinned to MoUI `0.11.2`.

## Setup

The preferred path is an installed `moui` CLI:

```sh
moui --version
moon update
moui doctor --json
```

For this spike, the CLI resolved to `moui 0.11.2` at `~/.moon/bin/moui`. If that executable is unavailable, install the CLI from a MoUI checkout as documented:

```sh
cd ~/Code/MoUI
moon install ./moui_cli/cmd/moui
```

The legacy `moon run --manifest ~/Code/MoUI/tools/moui/moon.mod` form suggested for this spike is rejected by the current `moon` CLI (`unexpected argument '--manifest'`); see `docs/evidence/15-cli-fallback.txt`.

No project-local copy of MoUI's `scripts/` directory is present or required.

### Native Linux prerequisite

MoUI 0.11.2 links the Skia/Linux host with `-lvulkan`. Ubuntu 24.04 provides `libvulkan.so.1` but may omit the unversioned name. The recorded workaround is:

```sh
ln -sfn /usr/lib/x86_64-linux-gnu/libvulkan.so.1 "$HOME/.local/lib/libvulkan.so"
export LIBRARY_PATH="$HOME/.local/lib"
```

Without this workaround, native host build/test fails at link time; see `docs/evidence/05-agent-inspect-link-failure.txt` and `docs/evidence/05b-vulkan-workaround.txt`.

## Development and checks

```sh
moui dev web_wasm --target wasm-gc --once --json
LIBRARY_PATH="$HOME/.local/lib" moui dev linux_skia --target native --once --json

moon check --target native
moon check --target wasm-gc
export LIBRARY_PATH="$HOME/.local/lib"
moon test --target native
moon test --target wasm-gc

moon build web_wasm --target wasm-gc
moon build linux_skia --target native
```

Run the native host directly with:

```sh
LIBRARY_PATH="$HOME/.local/lib" moon run linux_skia --target native
```

Serve `web_wasm/index.html` over static HTTP and open it in a WebGPU-capable browser. Do not use MoUI's repository scripts for either workflow.

For native runs from the repository root, `fixtures/sample_feed.json` is loaded from disk and `moreader-read-state.txt` is written in the working directory. If the fixture cannot be read, the embedded fixture remains active. Packaged native apps therefore retain offline sample content even when fixtures are absent from the launch directory.

## Agent inspection and end-to-end drive

```sh
moui agent describe --project . --json
moui agent inspect --project . --json
moui agent drive --project . --script docs/evidence/drive-script.json --json
moui agent validate --project . --json
```

The drive script replays semantic actions and assertions covering:

1. Startup with four offline articles and persisted read state.
2. OPML path entry and import of three subscriptions.
3. Chinese title search, no-match empty state, and query clearing.
4. Opening an article, Markdown detail rendering, read marking, and returning to the list.
5. Dark theme toggle and light theme restoration.
6. Chinese locale switch and translated interface text.

Seven screenshots are stored under `docs/evidence/drive-screenshots/`. The offscreen driver uses an in-memory fake service host seeded with the same local paths; native host wiring uses real `AppEnvironment` file services, and unit tests verify OPML/JSON reads plus read-state write persistence.

## Packaging

```sh
LIBRARY_PATH="$HOME/.local/lib" moui package linux . --json
moui package web . --json
```

The real packagers produce:

- `dist/linux/Moreader/`: native executable, `run.sh`, desktop entry, and manifest.
- `dist/web/moreader/`: static `index.html`, Wasm module, runtime files, and manifest.

The unified planner can also be inspected without writing artifacts:

```sh
moui package --platform web --platform linux --dry-run --json
```

Package output is intentionally gitignored. The observed `Moreader` naming, skipped external manifest validation, and CLI JSON/log mixing are documented below and in MoUI issue #175.

## Verification status

MoUI 0.11.2 supports `moui verify` only for `android`, `ios`, and `harmonyos`. External `web`/`linux` desktop projects have no supported `moui verify` command:

```sh
moui verify web moreader   # exit 2: unsupported platform
moui verify linux moreader # exit 2: unsupported platform
```

`moui agent validate` records verify as skipped and still returns `ok: true`. Do not treat skipped verify as proof of runtime provenance. This is the main unresolved gap in the requested `new → dev → inspect → package → verify` chain and is tracked in MoUI issue #175.

## Known scaffold and CLI friction

All findings, reproduction outputs, and evidence filenames are consolidated in `docs/spike-report.md` and tracked at [wzzc-dev/MoUI#175](https://github.com/wzzc-dev/MoUI/issues/175):

- A stale `0.10.7` executable on the local PATH had to be replaced with the fresh `0.11.2` CLI; doctor does not report executable provenance.
- The suggested `moon run --manifest ...` fallback is no longer accepted by the current `moon` CLI; use documented `moon install ./moui_cli/cmd/moui` from a checkout.
- `moui new` rejects any existing target directory, so the scaffold was generated in a fresh temporary path and copied here.
- The `counter` scaffold omits XML/JSON/i18n/richtext/services wiring needed by this MVP and does not show `program_with_environment` or web async file completion hooks.
- Native Linux hosting requires the Vulkan symlink workaround above.
- `virtual_list` nested directly in `column` expanded to full item extent; wrapping it in a fixed-size `frame` restores viewport scrolling.
- `searchbar` has a fixed 240-by-40 footprint and limited sizing/style options.
- `moui dev --once --json` and real packaging commands mix build logs before JSON output.
- Package names ignore `moui.project.json.title`; Linux dry-run ignores `--json`; package manifest validation is skipped because the external project has no MoUI validator script; web packaging emits unrelated native-strip warnings.

## Evidence

`docs/evidence/` includes the fresh scaffold, provenance checks, `moui doctor`, dev builds, a 121-node one-frame inspect report, a 48-step/7-screenshot drive report, unified package planning, actual Linux/web package outputs, manifest docs drift, unsupported verify attempts, agent validate, and full native/wasm acceptance command logs.
