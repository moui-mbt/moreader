# MoReader

MoReader is a small, local-first RSS reader built as an external-consumer spike for MoUI 0.11.3. Its purpose is to prove that a project created with `moui new` can move through development, inspection, packaging, and validation without cloning MoUI or copying its repository scripts.

The files in `docs/evidence/` and `docs/spike-report.md` preserve the historical MoUI 0.11.2 adoption baseline.

This is intentionally an MVP, not a polished RSS client. It performs no feed fetching, subscription refresh, or push work and has no HTTP client dependency.

## Screenshots

These screenshots are from the historical MoUI 0.11.2 drive run stored under `docs/evidence/drive-screenshots/`.

<table>
  <tr>
    <td>
      <img src="docs/evidence/drive-screenshots/initial.png" width="420" alt="MoReader initial light-theme list view with local OPML path, three subscriptions, and four offline articles" />
      <br />
      Initial light-theme list view with the local OPML path, three subscriptions, and four offline articles.
    </td>
    <td>
      <img src="docs/evidence/drive-screenshots/search-zh.png" width="420" alt="MoReader title search for 中文 filtered to one matching offline article" />
      <br />
      Title search for 中文, filtered to one matching offline article.
    </td>
  </tr>
  <tr>
    <td>
      <img src="docs/evidence/drive-screenshots/article-detail.png" width="420" alt="MoReader Markdown-rendered article detail with metadata, read state, and a Back to list control" />
      <br />
      Markdown-rendered article detail with metadata, read state, and a Back to list control.
    </td>
    <td>
      <img src="docs/evidence/drive-screenshots/dark-chinese.png" width="420" alt="MoReader dark theme with Chinese interface labels and four offline articles" />
      <br />
      Dark theme with Chinese interface labels and four offline articles.
    </td>
  </tr>
</table>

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
| `docs/evidence/` | Historical MoUI 0.11.2 agent, packaging, build, and visual evidence |
| `docs/spike-report.md` | Historical MoUI 0.11.2 chain status, friction inventory, and acceptance results |
| `.moui/dev.mjs` | Generated MoUI 0.11.3 scaffold dev runner, byte-identical to fresh `moui new` output |

`moui.project.json` declares module `moui-mbt/moreader`, id `moreader`, title `MoReader`, renderer `skia`, and platforms `web` and `linux`. Runtime dependencies are pinned to MoUI `0.11.3`.

## Setup

The preferred path is an installed `moui` CLI:

```sh
moui --version
moon update
moui doctor --json
```

For this upgrade, the CLI resolved to `moui 0.11.3` at `~/.moon/bin/moui`. Install that version from Mooncakes:

```sh
moon install wzzc-dev/moui_cli/cmd/moui@0.11.3
```

From a MoUI checkout, the equivalent installation is:

```sh
cd ~/Code/MoUI
moon install ./moui_cli/cmd/moui
```

The legacy `moon run --manifest ~/Code/MoUI/tools/moui/moon.mod` form suggested for this spike is rejected by the current `moon` CLI (`unexpected argument '--manifest'`); see `docs/evidence/15-cli-fallback.txt`.

No project-local copy of MoUI's `scripts/` directory is present or required.

### Native Linux Vulkan linking

MoUI 0.11.3 links the Skia/Linux host with `-l:libvulkan.so.1`, so Ubuntu 24.04 only needs `libvulkan1` installed; no unversioned `libvulkan.so` symlink or `LIBRARY_PATH` override is required. `moui doctor --json` reports a linkable loader or remediation. The old 0.11.2 symlink workaround remains as historical evidence in `docs/evidence/05-agent-inspect-link-failure.txt` and `docs/evidence/05b-vulkan-workaround.txt`.

## Development and checks

```sh
moui dev web_wasm --target wasm-gc --once --json
moui dev linux_skia --target native --once --json

moon check --target native
moon check --target wasm-gc
moon test --target native
moon test --target wasm-gc

moon build web_wasm --target wasm-gc
moon build linux_skia --target native
moon fmt --check
```

The generated runner emits one schema-1 JSON envelope on stdout for `--once --json`; Moon build diagnostics stay on stderr.

Run the native host directly with:

```sh
moon run linux_skia --target native
```

Serve `web_wasm/index.html` over static HTTP and open it in a WebGPU-capable browser. Do not use MoUI's repository scripts for either workflow.

For native runs from the repository root, `fixtures/sample_feed.json` is loaded from disk and `moreader-read-state.txt` is written in the working directory. If the fixture cannot be read, the embedded fixture remains active. Packaged native apps therefore retain offline sample content even when fixtures are absent from the launch directory.

## Agent inspection and end-to-end drive

```sh
moui agent describe --project . --json
moui agent inspect --project . --json
moui agent drive --project . --script docs/evidence/drive-script.json --json
moui agent validate --project . --checks doctor,build,test --json
```

The drive script replays semantic actions and assertions covering:

1. Startup with four offline articles and persisted read state.
2. OPML path entry and import of three subscriptions.
3. Chinese title search, no-match empty state, and query clearing.
4. Opening an article, Markdown detail rendering, read marking, and returning to the list.
5. Dark theme toggle and light theme restoration.
6. Chinese locale switch and translated interface text.

The original seven screenshots are stored under `docs/evidence/drive-screenshots/`. A new drive run writes seven screenshots to `moui-drive/`. The offscreen driver uses an in-memory fake service host seeded with the same local paths; native host wiring uses real `AppEnvironment` file services, and unit tests verify OPML/JSON reads plus read-state write persistence.

## Packaging

```sh
moui package linux . --json
moui package web . --json
```

The real packagers produce:

- `dist/linux/MoReader/`: native executable, `run.sh`, desktop entry, and manifest.
- `dist/web/MoReader/`: static `index.html`, Wasm module, runtime files, and manifest.

Both packagers resolve the project identity `MoReader`, validate generated manifests in-process, and emit JSON on stdout while build diagnostics stay on stderr. Positional dry-runs use the same identity and JSON envelope, reporting validation as not-run because no manifest is written.

The unified planner can also be inspected without writing artifacts:

```sh
moui package --platform web --platform linux --dry-run --json
```

Package output is intentionally gitignored. The historical 0.11.2 naming, skipped validation, and JSON/log mixing findings remain in `docs/spike-report.md`.

## Verification status

MoUI 0.11.3 deliberately reserves `moui verify` for embedded-runtime mobile targets (`android`, `ios`, and `harmonyos`). Desktop and Web acceptance stops at inspect, drive, validate, and packaged artifacts. `moui verify web moreader` and `moui verify linux moreader` exit 2 with a command error explaining that desktop/web runtime verification is not covered:

```sh
moui verify web moreader   # exit 2: desktop/web runtime verification not covered
moui verify linux moreader # exit 2: desktop/web runtime verification not covered
```

Since `verify` is a required check, the default `moui agent validate --project . --json` marks it skipped for this external desktop/web project and exits 1 with `error.code = "runtime_evidence_missing"`. Intentional desktop/web validation uses `--checks doctor,build,test`, which exits 0 with doctor, build, and test passing. Do not treat skipped verify as proof of runtime provenance.

## Upgrade notes and remaining limitations

MoUI [0.11.3 release notes](https://github.com/wzzc-dev/MoUI/blob/0.11.3/docs/releases/0.11.3.md) address the adoption gaps recorded during the 0.11.2 baseline:

- `moui doctor --json` reports invoked/PATH executable provenance and fails when PATH resolves to a stale or version-mismatched CLI.
- `moui dev --once --json` emits one schema-1 envelope on stdout and routes build diagnostics to stderr; the generated runner matches fresh 0.11.3 scaffold output.
- Packaging resolves `MoReader` identity, validates manifests in-process, and keeps diagnostics off stdout.
- Linux Skia links `libvulkan.so.1` directly and doctor reports the missing-package remediation.
- The 0.11.3 scaffold now imports services, wires `program_with_environment`, shares the Web route source, and documents the `virtual_list`/`searchbar` contracts.

Remaining limitations:

- Desktop/Web runtime verification is intentionally unsupported; use `moui agent validate --checks doctor,build,test`.
- `moon run --manifest ...` remains rejected by the current `moon`; install the CLI through Mooncakes or `moon install ./moui_cli/cmd/moui`.
- `moui new` still requires a non-existing target directory.
- `virtual_list` still needs a fixed-height `frame` wrapper inside a `column`; `searchbar` retains a fixed 240×40 footprint.

## Evidence

`docs/evidence/` preserves the historical 0.11.2 baseline: fresh scaffold, provenance checks, `moui doctor`, dev builds, a 121-node one-frame inspect report, a 48-step/7-screenshot drive report, unified package planning, actual Linux/web package outputs, manifest docs drift, unsupported verify attempts, agent validate, and full native/wasm acceptance command logs. Current 0.11.3 validation was rerun against the upgraded pins and is summarized in the upgrade notes above.
