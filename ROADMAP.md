# OvrCast roadmap

## September-December 2026 ecosystem delivery

Updated: 2026-09-13. Planning window ends 2026-12-13.

The [canonical ecosystem roadmap](../../IdeaProjects/cinemaphile/docs/ECOSYSTEM_ROADMAP.md) and its individual tickets own the
accepted two-pillar plan: film discovery through viewing and private archive moment search.
This repository retains its product authority and adopts append-only DAG nodes for appropriate
durable owned state, with rebuildable projections, retained import snapshots and explicit rollback.
Existing node/claim contracts remain compatible; secrets, transient UI and disposable caches do not
become permanent graph payloads. FUTO-derived projects are exempt from internal DAG migration.

All rows are planned, not implementation evidence. Complete after predecessor acceptance, not
merely after its due date. Redo description dependencies are workflow gates, not native enforcement.

| Ticket | Due | Outcome | Depends on / complete after |
|---|---|---|---|
| [CME-004](../../IdeaProjects/cinemaphile/docs/roadmap/CME-004.md) | 2026-09-18 | Refresh OvrCast release and receiver acceptance baseline | None |
| [CME-005](../../IdeaProjects/cinemaphile/docs/roadmap/CME-005.md) | 2026-10-02 | Finish OvrCast advertised receiver quality | CME-004 |
| [CME-006](../../IdeaProjects/cinemaphile/docs/roadmap/CME-006.md) | 2026-10-09 | Publish and accept the OvrCast receiver release | CME-005 |
| [CME-015](../../IdeaProjects/cinemaphile/docs/roadmap/CME-015.md) | 2026-11-13 | Adopt a local DAG for OvrCast durable receiver state | CME-002, CME-006 |
| [CME-021](../../IdeaProjects/cinemaphile/docs/roadmap/CME-021.md) | 2026-11-20 | Accept authenticated Grayjay to OvrCast casting | CME-005, CME-017, CME-018 |
| [CME-029](../../IdeaProjects/cinemaphile/docs/roadmap/CME-029.md) | 2026-12-13 | Decide whether separate TV browsing earns a product | CME-026, CME-028 |

Required cross-project coordination: CME-002, CME-017, CME-026.

OvrCast is an independent implementation, so CME-015 covers local durable receiver state.
It follows receiver publication and never changes FCast packets or adds default watch-history
collection. FUTO forks, including future ones, retain their upstream architecture.

Acceptance and rollback are in each ticket. Use proportionate non-unit evidence under RAPID POC;
this roadmap update grants no blanket unit-test pass, media access, migration execution, public
claim expansion or store submission. Legacy roadmap items remain historical/backlog detail and
do not override this schedule or the current ecosystem authority.
