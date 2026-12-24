# MoReader external-adoption spike report

- Date: 2026-12-24
- Project: `moui-mbt/moreader`
- MoUI CLI/framework: `0.11.2` (renderer `skia`; targets `web`, `linux`)
- Friction issue: [wzzc-dev/MoUI#175](https://github.com/wzzc-dev/MoUI/issues/175)

## Goal and boundary

This spike evaluates MoUI's external-consumer path from an empty repository. MoReader is a local-first RSS MVP used as the vehicle for `new → dev → inspect → package → verify`.

The work stayed inside `moui-mbt/moreader`. The local `wzzc-dev/MoUI` checkout was pulled with `git pull --ff-only` to `ea3fd50fd` and remained clean; no MoUI source files were edited and no MoUI PR was opened. Frictions were recorded in MoUI issue #175.

No feed fetching, subscription update, push, or HTTP client was added. OPML `xmlUrl` values are parsed and displayed as metadata only. No project-local copy of MoUI's `scripts/` directory exists.

## Chain status

| Stage | Status | Result |
| --- | --- | --- |
| `new` | **Pass with friction** | `moui new` CLI `0.11.2` generated the web/linux/skia `counter` scaffold. It refuses an existing directory, so generation used a fresh `/tmp/moreader-scaffold-check` target and copied the scaffold into this repo. |
| `dev` | **Pass with friction** | `moui dev web_wasm --target wasm-gc --once --json` and `moui dev linux_skia --target native --once --json` both exited 0 at generation 1. Native linking required the Vulkan soname workaround. Human build lines precede the JSON envelope. |
| `inspect` | **Pass** | `moui agent inspect --project . --json` is `ok: true`: 1080×720 one-frame runtime/layout/render/semantics report, 121 view/layout nodes, 9 controls, 55 draw commands, and 32 semantics nodes. |
| `drive` | **Pass** | `moui agent drive --project . --script docs/evidence/drive-script.json --json` is `ok: true`: 48 steps, 23 assertions, 9 semantic actions, and 7 rendered screenshots. |
| `package` | **Partial / artifact pass** | Unified dry-run planning passed (`status: dry-run`). Real packagers produced Linux native and web static bundles with schema-1 manifests. Package identity ignored the project title, manifest validation reported skipped because no validator script exists, and logs preceded JSON. |
| `verify` | **Blocked / unsupported** | `moui verify web moreader` and `moui verify linux moreader` exit 2; CLI `0.11.2` supports verify only for Android/iOS/HarmonyOS. `moui agent validate` marks verify skipped yet returns overall `ok: true`. |

The requested chain is therefore complete through development, inspection, drive, and artifact packaging, but cannot complete `verify` for this external desktop/web project under MoUI `0.11.2`.

## MVP behavior

| Requirement | Implementation |
| --- | --- |
| OPML import | Path field and **Import OPML** action; XML parser extracts outlines with non-empty `xmlUrl`, reports malformed/empty documents and local read failures. |
| Offline reading | `fixtures/sample_feed.json` and an embedded copy; `virtual_list` article panel; `markdown_viewer` detail panel; no remote requests. |
| Search/filter | `searchbar` filters titles case-insensitively after trimming; empty state and result count are explicit. |
| Theme/i18n | Light/dark MoUI themes; English and Chinese catalogs cover labels, statuses, footer, and controls. |
| Persistence | Opening an unread article writes `moreader-read-state.txt` through MoUI file services; startup restores the file. Native hosts use real `AppEnvironment` services. |

The offscreen `program()` used by agent commands wires `FakeAppServices` seeded with the same fixture and read-state paths. Native `linux_skia/main.mbt` injects `@platform_host.app_environment()`, and the web host injects route-backed services with text-file completion exports. Tests exercise the parser/reducer/file-service effects directly.

## End-to-end drive coverage

The drive script in `docs/evidence/drive-script.json` exercises the app only through MoUI semantics actions and assertions:

1. Loads four offline articles from `fixtures/sample_feed.json` and observes persisted state (`Building a tiny OPML importer · Read`).
2. Enters `fixtures/sample.opml`, activates import, and asserts `Imported 3 feeds` and `Subscriptions (3)`.
3. Searches the Chinese title `中文 RSS 离线阅读实验`, observes a one-result summary, searches a nonexistent title to assert the empty state, then clears to restore all four articles.
4. Opens an article, asserts rendered Markdown text, observes it marked `Read`, and returns to the list.
5. Enables dark mode, asserts translated/updated state, then restores light mode.
6. Switches to `zh-CN` and asserts translated label, heading, detail prompt, and status text.

Two independent persistence checks are present:

- Unit test `opening an unread article persists read state through fake file services` verifies the write call and read-back contains `offline-4\na1\n` after opening a new article.
- The native host is wired to real platform file services; packaged/offscreen runs retain embedded content so samples remain available.

The offscreen screenshots at 2160×1440 were reviewed after the `virtual_list` frame fix. List viewport clipping, footer overlap, article detail, dark theme, and Chinese layout are visible without the earlier overlap. Files are in `docs/evidence/drive-screenshots/`.

## Validation results

All root commands were rerun after the final layout change; raw output is in `docs/evidence/11-root-acceptance.txt`.

| Command | Result |
| --- | --- |
| `moon check --target native` | Pass |
| `moon check --target wasm-gc` | Pass |
| `moon test app --target native` | Pass, 10/10 |
| `moon test app --target wasm-gc` | Pass, 10/10 |
| `moon test --target native` (without workaround) | Link fail: `cannot find -lvulkan` |
| `LIBRARY_PATH="$HOME/.local/lib" moon test --target native` | Pass, 10/10 |
| `moon test --target wasm-gc` | Pass, 10/10 |
| `moon build web_wasm --target wasm-gc` | Pass |
| `LIBRARY_PATH="$HOME/.local/lib" moon build linux_skia --target native` | Pass |
| `moui agent validate --project . --json` | `ok: true`; doctor/build/test pass, verify skipped |
| `moui agent describe --project . --json` | Pass; semantics catalog refreshed after layout change |

`moui doctor --json` reports `ok: true` with only a Wayland display warning. That warning is environmental; offscreen agent inspection/drive does not require a live display.

The app parser tests cover OPML entity decoding/folders/malformed XML, feed JSON shape/field validation, read-state trim/dedup/serialization, title search, theme/locale transitions, empty/missing OPML paths, and read-state write behavior.

## Package outputs

The packager used `.moui/dev.mjs` only through the CLI for development; packaging was performed by the installed `moui` CLI and did not use a copied MoUI script. The actual artifact inventory, hashes, and manifests are archived in `docs/evidence/14-package-artifacts.txt`.

| Command | Outcome |
| --- | --- |
| `moui package --platform web --platform linux --dry-run --json` | Unified schema-1 plan, two artifacts, `ok: true` |
| `LIBRARY_PATH="$HOME/.local/lib" moui package linux . --json` | Release native build plus `dist/linux/Moreader/` bundle; `ok: true` |
| `moui package web . --json` | Release wasm build plus standalone fallback `dist/web/moreader/` bundle; `ok: true` |

The web bundle rewrote `index.html` to reference `./runtime.js` and `./web_wasm.wasm`, includes browser/canvas2d runtimes, and needs static HTTP only. `dist/` is gitignored; the manifests and integrity metadata are preserved under `docs/evidence/`.

## Scaffold and CLI friction

All items below are included in [wzzc-dev/MoUI#175](https://github.com/wzzc-dev/MoUI/issues/175), ordered by impact.

1. **No desktop/web verify path:** `moui verify` accepts only mobile platforms. An external web/linux app cannot produce verification evidence, while `agent validate` returns `ok: true` with verify skipped.
2. **Package ignores project title:** `moui.project.json` says `MoReader`, but actual and dry-run packaging report `app: Moreader`; Linux emits `dist/linux/Moreader`, web emits `dist/web/moreader`, and both manifests record `appName: Moreader`.
3. **Packaging depends on an external validator script:** Real packaging reports `manifest validation skipped (validator script not found)` for a legitimate project with no `scripts/` directory. Web packaging also emits unrelated native-strip warnings.
4. **Package CLI documentation/route drift:** Positional `moui package linux . --dry-run --json` emits human text and `--linux-format=deb --dry-run --json` emits JSON, while top-level help describes a unified planner and docs describe positional bundle/deb commands.
5. **Native Linux Vulkan link:** Ubuntu 24.04 exposes `libvulkan.so.1` but not `libvulkan.so`; doctor reports `ok: true`, then the linker requests `-lvulkan`. A user-local symlink plus `LIBRARY_PATH` resolves it. The initial inspect and root-native test failure, plus the workaround, are in evidence.
6. **Scaffold-to-feature wiring gaps:** The `counter` template lacks XML/JSON/i18n/richtext/services dependencies; real local files require `program_with_environment`, `AppEnvironment`, host-specific injection, and web completion exports. These are not shown in the starter.
7. **`virtual_list` viewport contract:** Nesting it directly in `column` expanded to the full item extent and overlapped the footer. A fixed `frame(... width=336, height=270)` provided the intended viewport. Offset/on_scroll ownership and empty-state behavior required inference from implementation/source.
8. **`searchbar` sizing surface:** It rendered at a fixed small footprint with limited sizing/style API, making header alignment awkward.
9. **Machine-readable log mixing:** `moui dev --once --json` and real package commands print Moon build logs before the JSON envelope, so stdout cannot be parsed directly as one JSON document.
10. **CLI provenance:** A stale `moui 0.10.7` executable was observed on PATH initially and was replaced with the fresh `0.11.2` binary; doctor does not flag stale executable provenance. (This was an environment observation, lower priority than CLI behavior gaps.)
11. **`moui new` target policy:** Creating directly into an existing empty repository fails with `target already exists`; a temporary scaffold plus copy avoids it.
12. **Legacy bootstrap fallback:** `moon run --manifest ~/Code/MoUI/tools/moui/moon.mod -- --version` exits 2 because current `moon` rejects `--manifest`. The documented checkout alternative is `moon install ./moui_cli/cmd/moui`; the failed invocation is preserved in `15-cli-fallback.txt`.

## Artifact provenance

- `.moui/dev.mjs` is generated by `moui new`; `00-dev-runner-provenance.txt` records its byte identity with the fresh scaffold and SHA-256 `d67bea460c0f8117ce651e84d5689049a7949a42b848a4d5951ffa1a57d15e31` (6521 bytes).
- MoUI repository `scripts/moui-dev.mjs` is different (`76802c…`, 36707 bytes), and there is no local project `scripts/` directory.
- MoUI checkout: clean `ea3fd50fd`; no MoUI edits or PR.

## Evidence index

- `00-new-scaffold.txt`, `00-dev-runner-provenance.txt`, `00-agent-describe.json`
- `01-cli-doctor.txt`, `02-dev-web.txt`, `03-dev-native.txt`
- `04-package-dry-run.json`, `05-agent-inspect-link-failure.txt`, `05b-vulkan-workaround.txt`, `05-agent-inspect.json`
- `06-agent-drive.json`, `drive-script.json`, `drive-screenshots/`
- `07-package.json`, `07b-package-doc-drift.txt`, `08-agent-validate.json`, `09-verify-unsupported.txt`
- `10-moon-check-test-build.txt`, `11-root-acceptance.txt`
- `12-package-linux.txt`, `13-package-web.txt`, `14-package-artifacts.txt`
- `15-cli-fallback.txt`
