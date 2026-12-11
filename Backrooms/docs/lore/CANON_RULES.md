# Canon rules

The Backrooms has no single canon. The game treats each interpretation as a separate ruleset and never mixes
them on its own.

## Canons

| Id | What it is | Scope in the game |
|---|---|---|
| `original-2019` | The May 2019 4chan /x/ thread: the image and the reply about noclipping out of reality | One place (the Backrooms) and an unnamed presence that is only heard. No level numbers, no named entities, no exits. |
| `wikidot` | The collaborative Backrooms wiki on wikidot | Numbered levels, entities and exits as written on specific page revisions |
| `fandom-historical` | Historical revisions of the Fandom wiki, which diverged from wikidot | Same, but every record pins an `oldid` revision |
| `kane-pixels` | Kane Parsons' found-footage series (first video 7 January 2022) | Only facts about what is shown; no footage, characters or likenesses are reproduced |

## Verification tiers

| Tier | Meaning | Allowed as |
|---|---|---|
| `primary` | Checked against the original post, page revision or video, with URL, revision/timestamp and access date | Anything |
| `secondary` | Consistent in at least two independent secondary sources | Default content ("Primary + secondary" filter) |
| `unverified` | One secondary source, a search summary, or a placeholder | Only when the host chooses "Everything", and marked as such in the HUD |

As of v0.1.0 **no record is primary**: the wikis, Reddit, YouTube and archive.org were not reachable from the
build environment. This is the most important research task (`RESEARCH_BACKLOG.md`).

## Rules for content

1. No entity, level, exit or mechanic without a lore record. A design need is not a source.
2. Where a canon says nothing (what the 2019 presence looks like, how it attacks), the game shows nothing:
   sound, absence, implication. Presentation choices (lighting, audio design) are allowed and labelled as
   such in the record (`"audio": "... (presentation choice, not lore)"`).
3. Records are never copied between canons. If wikidot and Fandom describe "Level 0" differently, they are
   two records.
4. Quotes are short fragments for identification only. The game ships no copied wiki prose.
5. `brcli lore-validate Content/Lore` must report 0 errors before a commit that changes lore.

## Runtime

`FLevelGraph::Build(db, canon, minTier)` links only records of one canon at or above the tier. The expedition
setup shows per canon: best tier, number of places and entities. If no implemented place passes the filter,
"Begin" is disabled with an explanation instead of silently falling back to another canon.
