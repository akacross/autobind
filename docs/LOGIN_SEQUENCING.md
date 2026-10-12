# Login command sequencing

Implemented locally for autobind 1.8.32b65, vstorage 0.1.6 and wanted 0.2.6.
No pushes, tags or release uploads are part of this change.

## Behavior

`akacross.login` derives each state's login from welcome/org chat, spawn,
object-loading textdraws and dialog events. Outdoors it waits two seconds
from spawn; indoors it waits through loading plus 1.5 seconds. The `rp.stats`
owner sends once, with at most one retry after an unanswered eight-second
wait. Rejected local sends consume no attempt. After the second timeout the
in-flight guard clears, and commands-scope debug logs explain the sequence;
giving up on stats is a warning.

Storage is armed by character and welcome epoch, so reconnecting as the same
character still reads once. It waits three seconds after the org line, or
uses a twelve-second fallback. The read is never automatically retried, and
its driver intent is cleared on timeout so it cannot consume the user's next
dialog. `Read storage once after login` defaults on.

Horizon wanted waits at least twenty seconds from world readiness and reserves
storage's response timeout plus a three-second gap. Common delays, including
mute, focus/AFK and dialogs, move the predicted storage reservation. It retries
at the existing refresh interval until a real listing or empty-list reply is
parsed. `First /wanted after login` is configurable from ten to sixty seconds.
After a reply its existing refresh behavior resumes. Paraiso is unchanged.

User commands are no longer blocked by object loading. The existing autobind
mute and AFK rules remain. `/stats` and `/ab detectmode` refuse a duplicate only
while a locally observed request is actually in flight. A manual stats request
before the automatic one satisfies that pending request and is not retried.

## Limit of the requested cross-state guarantee

Absolute order and a three-second gap for **every possible delay** cannot be
proved from the permitted observations. A disabled storage setting or a busy
driver is private to vstorage. Wanted cannot distinguish "no storage mod" from
"storage will send later after its private guard clears". If vstorage's read is
held past wanted's predicted slot, enabling it or completing the busy action
can still produce a late storage read. Owner changes during an unanswered stats
request likewise do not carry the previous owner's attempt count.

The implementation preserves the requested no-messaging rule, one-shot storage
read and timeout fallback. It does not pretend a predicted slot proves another
state sent. A strict universal guarantee would need an observable send, a
single owner for the whole sequence, or a rule expiring late storage reads;
each changes a constraint in the request. The covered public-event scenarios
are tested with independent module instances.

## Differences found in the code

- Autobind's chat handler lives in `lib/autobind/chat.lua`, not its entry.
  That existing handler feeds login events; no competing handler is installed.
- Neither standalone script had a stats sender. Both now tick the shared
  actuator, independent of whether their overlay is enabled.
- `rp.setup` registered `rp.stats` only for a soft-required claims instance.
  It now registers with an injected instance too (`rp` 0.2.4). Claims resolution
  is unchanged: existing supersedes/priority settings decide the sender, which
  need not be autobind when all three scripts are loaded.
- Storage dialogs are canceled and suppressed inside the incoming RPC. The
  native dialog flag can miss them entirely. All three entries observe dialog
  hooks as well as polling, and wanted retains the full timeout fallback.
- Vstorage had no player-activity tracker. Its existing state module now derives
  AFK, focus and spectating using wanted's rules; no wanted-module dependency
  was introduced into the standalone storage release.
- Config defaults live in the entries. The two defaults were added there and
  their controls added in settings modules, using the existing config system.
- Paraiso wanted already sends a panel-toggle command (with bounded reopening
  attempts); it is not a passive source. Its behavior was left unchanged.
- Wanted was already 0.2.6 in both working and release copies. That explicitly
  requested version is retained, with a new changelog entry.
- Standalone mods have no separate changelog files. Their existing aggregate
  `docs/MOD_CHANGELOGS.md` style is used and copied into both release repos.
- The manifest generator derives its file list from dependency/require closure.
  Adding login to the entries and self-heal lists includes it automatically.
  Manifest hashes are generated, never hand-edited.
- Autobind's sync script deleted **all** files named `manifest.lua`, including
  `lib/akacross/test/manifest.lua`, the generator. It now removes only the
  installed autobind manifest. The shared generator survives and stays identical.
- All release repositories were dirty before this task. Their original files
  and status are backed up under `/tmp/login-sequencing-before`. Task commits
  are prepared separately from pre-existing edits; synchronization can leave
  those pre-existing/source-copy differences unstaged.

## Files changed for this task

All three releases: `lib/akacross/login.lua`, `lib/akacross/rp.lua`,
`lib/akacross/test/login_test.lua`, `lib/akacross/test/rp_test.lua`, and this report. The existing scoped logger
`lib/akacross/log.lua` is included as a prerequisite in the local commits.

Autobind: `autobind.lua`, `lib/autobind/chat.lua`, `features.lua`, `commands.lua`,
`lib/autobind/test/login_test.lua`, `lib/autobind/test/check.sh`, `CHANGELOG.md`,
`changelog.json`, `docs/MOD_CHANGELOGS.md`, and `sync.sh`.

Vstorage: `vstorage.lua`, `lib/vstorage/driver.lua`, `settings.lua`, `state.lua`,
`lib/vstorage/test/vstorage_test.lua`, and `docs/MOD_CHANGELOGS.md`.

Wanted: `wanted.lua`, `lib/wanted/state.lua`, `source/hrp.lua`, `settings.lua`,
`lib/wanted/test/wanted_test.lua`, and `docs/MOD_CHANGELOGS.md`.

Moondev: `tests/login_sequence.lua` runs the regression suite against the game
workspace using LuaJIT, the interpreter used by `tests/selftest.sh`.

## Validation

- `luajit /mnt/data/Projects/samp/moondev/tests/login_sequence.lua`:
  64 assertions passed, covering the eight requested scenarios and extra cases
  for native errors, manual stats, custom delay, snapshots and prolonged mute.
- Autobind's production command-hook regression: 17 assertions passed.
- Roleplay tests: 98 passed, 0 failed.
- Storage tests: 213 passed, 0 failed; storage runner also checks dependencies,
  exports and foreign dependencies.
- Wanted tests: 243 passed, 0 failed; full wanted runner passes.
- Manifest checks: autobind 118 files, vstorage 65, wanted 64; zero problems.
- Full autobind runner: syntax, dependency, global and export checks pass.
  Its compatibility audit reports 11 pre-existing failures in unchanged
  `hitinformer.lua`, `lib/hitinformer/effects.lua` and `settings.lua` concerning
  removed ImFont.FontSize/Scale members. These are outside this change.

- MD5 comparison: all 119 files in `lib/akacross` are byte-identical across
  the game workspace and all three synchronized release worktrees.
- LuaJIT syntax: 523 Lua files parsed across all four locations before generating
  the three release manifests; all 526 pass with generated manifests present.
  Static searches confirm no welcome-handler
  stats send and no two-second stats resend thread remain.
- The isolated commit trees also pass the shared sequence, autobind command-hook,
  storage and wanted regressions. Full release-tree runners are unavailable:
  the original release commits omit the shared shell check runner.

Local commits contain the login changes and their existing scoped-logger
prerequisite. Unrelated source/worktree changes remain unstaged. Generated
release manifests are built from the isolated committed trees and pinned to
those immutable source commit IDs; they do not claim to describe the remaining
dirty worktree edits. They are local review artifacts, not published releases.

## Local source commits and manifests

All three repositories are on `login-sequencing`. Source commits:

- autobind: `36fdbafdc67b3f9319073e45bb45be0629ee0faf`
- vstorage: `e008380dd3040133ab39188cc374d03fce0fb8b2`
- wanted: `7960be9c3177cd2325455112f3ddab24c35811ca`

Generated manifests include `akacross/login.lua` and require version `>=0.1.0`.
Every entry/library hash and size was checked against its pinned Git commit:
116 for autobind, 63 for vstorage, 63 for wanted (including each entry).
Autobind's generated `update.json` includes login in its legacy file list and
records version 1.8.32b65. A separate local artifact commit records the manifests
and this final report. The 119-file shared-runtime parity is for the synchronized
worktrees; pre-existing edits deliberately remain outside the task commits.

## In-game checks still required

1. Outdoors, enable commands debug logging in the actual stats-owning script.
   Check one stats request, one storage read and wanted after the configured floor.
2. Indoors, verify that stats waits for Objects loaded plus settling and has
   no two-second resend loop.
3. Type commands during loading. Type `/stats` during and after the automatic
   request's reply timeout; only the in-flight duplicate should be refused.
4. Disable Read storage once after login and reconnect; no automatic read.
5. Verify empty wanted replies, mute/alt-tab recovery, same-character reconnect,
   and storage dialog visibility across real MoonLoader Lua states.

Real SA-MP RPC hook ordering, suppression across scripts, server reply latency,
spam-mute behavior and the two rendered settings controls cannot be verified
with host tests alone.
