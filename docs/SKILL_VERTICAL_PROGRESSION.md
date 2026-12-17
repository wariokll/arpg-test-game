# Route to twenty meaningful actions

## Honest denominator

Target for the vertical slice: ~20 independently selectable actions across two origins: **two common + nine for each origin**. This implies two common + up to four class actions actually equipped in a fight, not twenty buttons, and no counting follow-ups, enemies, numerical variants, or inactive entries. Today the live count is four: light, dash, guard, mine. Two others are training-scene prototypes, two more have only executable design drills. There are **zero** new accepted campaign actions below.

| ID / action | Status | Distinct lever, or baseline role | Scenario in which to deliberately skip it |
|---|---|---|---|
| Common: light | Live | Immediate short-arc contact, spends no specialty | Opponent out of reach; action commitment misses the parry window |
| Common: dash | Live | Short timed evasion and displacement | Destination lies in the *next* threat lane or crosses a safe position |
| Страж: guard | Live | Timed defense can open follow-up | An avoidable disk is already far away; wasting readiness loses a better later parry |
| Страж: shove | Training scene | Spend earned charge on actual opponent displacement | Contact would secure lethal damage or the opponent already locked an attack |
| Страж: stone_debt | Design drill | Bank an unspent riposte for the next pursuit stop | Immediate riposte would finish the fight; committed windows are untouched |
| Страж: bulwark_oath | Proposal | Hold a facing brace that trades movement for absorbing a limited frontal projectile; unlike parry no riposte | An area or flanking attack bypasses the held facing; dash would exit |
| Страж: break_stride | Proposal | Commit to a delayed short intercept that only interrupts an opponent moving *toward* the line at release | Opponent holds position or walls force a side angle; an immediate normal strike connects |
| Страж: ward_post | Proposal | Plant a stationary post that splits a **future** hazard only when hit from its guarded side; cannot alter a locked warning | Post on the wrong side leaves the player's escape lane worse or gives no protection |
| Страж: shoulder_vault | Proposal | Cross behind a nearby parryable, recovering opponent by committed traversal without invulnerability | Enemy is moving or rear landing is threatened; ordinary dash stays safer |
| Страж: bind_plate | Proposal | Attach a temporary directional armor restriction after a visible flank; permits ally/companion hits from other sides only when those systems exist. For solo slice prototype, make attempted *enemy pivot* spend one telegraphed beat, no damage/stat multiplier | Facing is already favourable or boss telegraph has locked; normal attack kills before delayed turn matters |
| Страж: unburden | Proposal | Voluntarily surrender stocked guard readiness to recover from one movement-root status before attack impact | No root, or enemy next attack need not be escaped; loses a valid parry |
| Ловчий: mine | Live | Pre-place an armed point whose entry matters | Enemy inside before arm stays inside or the retreat bypasses it |
| Ловчий: return_thread | Training scene | Recast to an earlier explicit location, no invulnerability | The anchor itself became the threatened location |
| Ловчий: false_trail | Design drill | Redirect one prospective warning without moving anyone | Bad decoy position moves the danger into planned exit; locked warning ignores it |
| Ловчий: draw_snare | Proposal | Lay a direction-sensitive trip line between two reachable points, triggers only on outward crossing and does not damage | Motion is along the line or toward caster; a normal mine could have hit |
| Ловчий: retract_mine | Proposal | Abort a live armed device to move it back toward caster and restart warmup; it cannot detonate in flight | Enemy would enter its existing lobe this tick; retrieval throws away a known hit |
| Ловчий: rig_cut | Proposal | Sever the caster's own tether/device at target endpoint to close a **future** route choice for marked enemies, not a damage attack, with explicit visible gate | Existing device would be useful on current route; elite taking non-gated bypass ignores it |
| Ловчий: slip_knot | Proposal | Plant a consumable one-tick cross-lane sidestep on entering its own line, using facing rather than target aim, no immunity | Trigger would shove caster into the forecast lunge path; ordinary movement does not auto-trigger |
| Ловчий: exposed_fuse | Proposal | Deliberately light a slow visible fuse that must stay in the enemy's sight; first enemy to break it relinquishes *its own next pursuit choice* to a predetermined fallback. No trap damage, no warning retarget | Enemy can pillar it from sight; ordinary mine works around the corner |
| Ловчий: cross_bearing | Proposal | Mark two separated points with deliberate releases, swapping which *armed mobile lure* will be pursued when the next valid pursue starts; neither mark itself steers an already-locked attack | Two markers compete and send pursuit away from prepared trap; false trail simpler for one warning |

Candidates with new AI objects, a root status, marked route choices, or multi-point inputs remain **speculation** until a minimal encounter with a genuine state transition demonstrates their lever. If a candidate reduces to a cooldown/DPS variant, depends on unavailable co-op, fails comparison, obscures an enemy telegraph, or is regularly better without a downside, replace it rather than counting it. Shared skill aliases, augments, and signature effects are excluded.

## Delivery sequence

1. Freeze V1 and lock v2 contract (strict slot validation, explicit press/hold/release, no change to legacy). Pair with Core and Meta on versioned reducer, trusted loadout and entitlement selection, no schema migration of old saves. Test half a dozen early loadouts with **actual controller and keyboard** from camp over a normal route.
2. Promote the four demonstrated actions individually, not a numerical catalog drop. Prove a paired better and worse situation with same attack frames plus combat authority, valid recovery, max four optional slots, role clarity, and no ability-selected client item IDs. Run neutral golden comparisons across both origins, fixture/elite/boss, ticket and resumed prefix.
3. Add two genuinely distinct actions per origin per wave, each with a read-only geometry/mechanic cue and a domain test against its closest relative (a decoy is not another anchor). Freeze each wave after controller prototypes; reject/balance candidates before filling the next wave. Prefer movement reaction, earned resource and intent/terrain choices over adding direct damage first. Run with both ready-state and wrong-time frames, no pending anchor exploit.
4. Gate the ~20 target with count from real eligible-and-bindable action manifest, not from this table. Demonstrate all actions through the public match input (training only does not count), at least two meaningful play styles per origin, boss route + extraction and resume, readable odd-size and pad layouts, held-out combat comparisons and independent playtest. Keep duration/FPS and release criteria separate from passing scripted assertions.
