# Evaluation Plan

## 1. Case studies

### Cases

| # | Case | Structure it tests | PGT features it exercises | Initiative |
|---|---|---|---|---|
| 1 | Zelda dungeon | Grid rooms, mostly a tree, small keys and a boss key | Graph editing, room allocation, lock-and-key | Mixed |
| 2 | Resident Evil, Spencer Mansion | Hub with spokes, typed keys, heavy backtracking, shortcuts that open later | Custom room designer, typed locks, shortcut keys, vaults | Mostly manual |
| 3 | Metroidvania region | Cycles, ability gates, organic caves, biomes | Braid and DLA modifiers, biome fill, cellular smoothing, WFC textures | Mostly generated |

### Procedure

Apply the same six steps to every case.

1. Target. Take a public map and encode its room graph with locks and keys. Record the source.
2. Reproduce. Build the level in PGT. Log every step as manual or generated.
3. Fidelity. Compare the target graph with the result: node and edge counts, cycles, lock order, and whether the validator reaches the exit.
4. Vary. Keep the recipe, change the seed, and generate N variants. Report the solvability rate and the graph metrics.
5. Revise. Regenerate one wing with partial regeneration. Report the cells that changed outside the selection.
6. Limits. Report what PGT cannot express for this case.

## 2. Scripted measurements

A script produces every number. Each measurement supports one claim.

Settings: all three cases, 100 seeds per recipe, one version of the tool for all runs. Record the version (the git commit) with the results.

Main claims: completable levels, local partial regeneration, cheaper partial regeneration, and varied output. The other rows are supporting data.

| Claim | Measurement | Case study step |
|---|---|---|
| Levels are completable | Share of N seeds where the validator reaches the exit | 4 |
| Partial regeneration is local | Cells changed outside the selection, cells changed inside it, and the validator result after the change | 5 |
| The result follows the design | Target graph against the realized region graph: nodes, edges, cycles, lock order | 3 |
| One recipe gives varied output | Spread of graph metrics over the N variants (an expressive range plot) | 4 |
| Partial regeneration is cheaper than a full run | Time per pass, and full run against partial run, as the graph grows | 5 |
| Runs are reproducible | Same seed twice, then compare a hash of the output | 4 |
| The designer chooses how much to automate | Count of manual and generated steps from the build log | 2 |

Notes:

- Known tool defects stay as they are. Entity scatter is not seeded, so two runs with the same seed can place entities differently. Do not report `failed_routes` or `wfc_contradictions`. Take timings from headless runs only, because editor runs include a 150 ms pause per snapshot.
- The validator is part of PGT. Add an independent search over position and inventory, written outside the tool, to confirm the solvability rate.
- Run the reproducibility test early. One seed does not control every random call.
- All measurements need a batch script for the rasterizer. The experiment runner sweeps graph recipes only.

## 3. Author walkthrough

A demonstration, not a user study. An author performs it.

Scenario (write it before the session): "The east wing of the Zelda dungeon is too linear. Rebuild it with another biome and keep the keys that the player already holds."

Record:

1. Each action the author takes, in order.
2. What the tool does in response, with before and after figures.
3. The number of actions and the time.
4. The same change without partial regeneration (full rerun, then manual repair), as a baseline.
