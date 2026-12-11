# Procedural Graph Tools (Charon): Feature Map

This file lists what the tool can do, as the code shows it on 2026-12-10. It does not use the README or `Documentation/` as a source of truth. Paths are relative to `graph-tools/scripts/` unless another root is given. Line numbers are approximate pointers.

## How to read this file

Method. The features were read from the code. Godot was not run. Status was judged from callers, signal connections, and scene files (`graph-tools/scenes/game_player.tscn`). Most UI parts are built in code with `.new()`, so a missing `.tscn` reference does not mean a feature is unwired.

Status values:

- works in editor UI: a button, menu, tool, or tab reaches the code.
- code present but not wired to UI: the code exists, but no UI path calls it, or the UI path does nothing.
- editor-only simulation: the feature simulates play inside the editor. No game build runs it.
- exported to game: the result is written to the raster JSON and the demo game reads it.
- documented but not found in code: the README or `Documentation/` describes it, and no code implements it.

Initiative values:

- designer: the designer makes the decision by hand.
- computer: the computer makes the decision. The designer only sets parameters.
- shared: the designer constrains or scopes the work, the computer fills it in, and the designer can revise the result.

Determinism column. "Seed" names the seed input. "Unseeded" lists calls that use Godot's global random generator, which the seed does not control. "Order-sensitive" means that a different storage order of nodes or edges can change the result.

Seed inputs in the tool:

- Graph pipeline: each modifier has its own `modifier_seed` string. There is no master seed. A blank seed calls `rng.randomize()` (`algorithms/transformations/graph_modifier.gd:43-48`).
- Rasterizer: one `realizer_seed` string from the Generator tab (UI default `research_01`, `realizer/ui/rasterizer_views/generator_tab_view.gd:70`). Each pass hashes it with its own suffix.
- Agents: each agent has `agent_seed`. A new agent starts from Godot's default generator state (`core/agent_simulation/agent_walker.gd:113-114`).

## 1. Graph authoring

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Graph model | Stores nodes, directed edge records, zones, and agents. An undirected edge is two records. | `core/graph.gd:1-36`, `add_edge` 149, `_add_directed_record` 160 | works in editor UI | designer: passive data | n/a |
| Node data | Each node has position, type (semantic category), room shape enum, and free `custom_data`. | `core/node_data.gd` | works in editor UI | designer | n/a |
| Zones | Grid regions with traversability, traversal cost, `allow_new_nodes`, and ports. Moving a node updates its zone membership. | `core/graph_zone.gd`, `Graph._sync_node_zone_membership` (`core/graph.gd:400`), `graph_tools/graph_tool_zone_brush.gd`, `controllers/zone_controller.gd` | works in editor UI | designer | Unseeded: zone color `randf()` (`zone_controller.gd:44`), cosmetic only |
| Undo and redo | Transaction history, capped at `MAX_HISTORY_STEPS`. Ctrl+Z, Ctrl+Y, Edit menu. | `core/editor/graph_history.gd`, `utils/graph_input_handler.gd:27,32`, `controllers/topbar_controller.gd:212` | works in editor UI | designer | n/a |
| Command pipeline | Every edit is a command with `execute` and `undo`: add, delete, move, connect, disconnect, set property, zone add/remove/edit, agent add/remove/update, batch. | `commands/graph_command.gd`, `commands/*.gd`, `GraphEditor._commit_command` (`core/graph_editor.gd:896`) | works in editor UI | designer | n/a |
| Select tool | Click, shift, and ctrl selection. Rectangle and lasso. Move. Scale and rotate handles for 2 or more nodes. | `graph_tools/graph_tool_select.gd:13,19-22,99-103` | works in editor UI | designer | n/a |
| Add node, connect, delete, knife cut tools | Basic graph edits. The knife removes edges crossed by a dragged line. | `graph_tools/graph_tool_add_node.gd`, `graph_tool_connect.gd`, `graph_tool_delete.gd`, `graph_tool_cut.gd` | works in editor UI | designer | n/a |
| Paint tool | Drags out a chain of nodes and edges. Brush size 1-10, circle or square. | `graph_tools/graph_tool_paint.gd:19-38` | works in editor UI | designer | n/a |
| Property paint | Paints a type or custom field onto nodes, edges, agents, or zones through `CmdSetProperty`. | `graph_tools/graph_tool_property_paint.gd:184,192` | works in editor UI | designer | n/a |
| Stamp and prefabs | Saves a selection as a JSON template. Loads a template and stamps it as one batch. ALT snaps to grid. | `graph_tools/graph_tool_stamp.gd:51`, `controllers/file_controller.gd:120-138,160-170,210` | works in editor UI | designer | n/a |
| Clipboard | Copy, cut, paste of subgraphs. | `utils/graph_clipboard.gd:9,77,96`, `utils/graph_input_handler.gd:38-48` | works in editor UI | designer | n/a |
| Inspectors | Context panels for node, edge, agent, zone. Edits go through commands. A node can force a custom room with `forced_room_uuid`. | `controllers/inspector_controller.gd:44-47`, `controllers/inspector/*.gd`, `inspector_node.gd:107-118` | works in editor UI | designer | n/a |
| Semantic registry and editor | Defines node and edge categories and properties, with display modes. Persists to the settings file. | `core/semantic_registry.gd:18-48,125`, `ui/semantic_data_editor.gd`, opened from `inspector_controller.gd:124` | works in editor UI | designer | n/a |
| Graph integrity repair | Removes broken edges and self-loops, rebuilds caches, cleans zone rosters. Runs after pipeline runs, loads, stamps, experiments. | `utils/graph_validator.gd:6` | works in editor UI | computer: runs on its own, no setting | Deterministic |
| Interactive buoyancy layout | Spring and repulsion layout that runs while the designer drags nodes. Graph menu 301-305. | `core/physics_simulation/buoyancy_engine.gd:50`, `core/graph_editor.gd:1056-1130`, `controllers/topbar_controller.gd:108-112,219-251` | works in editor UI | shared: the computer relaxes the layout, the designer drags and toggles it live | No RNG. With fusing on, the result is order-sensitive: thread results are merged in arrival order (`buoyancy_engine.gd:142,229-231`) |
| Path preview | Shows the path that an agent pathfinder computes between two nodes. | `core/graph_editor.gd:318-330` | works in editor UI | computer | Depends on the chosen pathfinder (see section 4) |

## 2. Pipeline modifiers

All 21 modifiers are listed in `GraphSettings.available_modifiers` (`core/graph_settings.gd:20-45`) and appear in the pipeline "Add" dropdown (`controllers/pipeline_controller.gd:124-132`). Every modifier also has the inherited `modifier_seed` parameter. No modifier file calls the global generator. All randomness goes through the modifier `rng` or `SeedUtils`.

Pipeline runner features:

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Run pipeline | Runs the stack in order, one worker task per modifier. A GENERATOR wipes the graph first. Each modifier becomes one undoable batch. The whole run is one undo transaction. Passes `touched_nodes` and `touched_edges` to the next step. | `controllers/pipeline_controller.gd:302-402`, `utils/graph_recorder.gd` | works in editor UI | computer: the designer orders the stack and sets parameters | Per-modifier seed. Blank seed is random (`graph_modifier.gd:43-48`) |
| Apply (additive) and Generate (wipe and apply) | Runs only the selected modifier on the main thread, on top of the current graph or after a wipe. | `controllers/pipeline_controller.gd:428-510` | works in editor UI | shared: the designer edits the graph, then applies one modifier to it, then can undo or keep editing | Same as above |
| "Affected by previous step" mask | Most modifiers have `target_mask`. Value 1 limits work to nodes the previous step touched. | `graph_modifier.gd:60-80` | works in editor UI | shared: the previous step scopes the next one | n/a |
| Recipe save and load | Writes `{meta, pipeline: [{name, settings}]}`. Loads by matching modifier display names. Does not save extracted patterns. | `utils/graph_serializer.gd:639-690`, `controllers/pipeline_controller.gd:520-558` | works in editor UI | designer | Recipe holds each `modifier_seed` |

Individual modifiers. Category: GEN generator, TOP topology, GEO geometry, SEM semantic. Initiative is "computer" for every modifier unless the row says otherwise, because the designer only sets parameters.

| # | Modifier | What it does | Evidence | Parameters (default) | Status | Initiative | Determinism |
|---|---|---|---|---|---|---|---|
| 1 | Generate Grid (GEN) | Builds a rectangular lattice. | `algorithms/transformations/trans_generate_grid.gd` | width 10, height 10, spacing_x 60, spacing_y 60, use_zones false | works in editor UI | computer | No RNG use. Fully deterministic |
| 2 | Generate Polar (GEN) | Builds a radial graph of wedges and rings. | `trans_generate_polar.gd` | wedges 6, radius 8, use_zones false | works in editor UI | computer | No RNG use |
| 3 | Generate DAG (GEN) | Builds a layered directed acyclic graph with root, sink, and depth tags. | `trans_generate_dag.gd:82-114` | total_nodes 15, num_layers 5, extra_edges 5, spacing_x 250, spacing_y 150, val_root "start", val_sink "boss", key_depth "dag_depth" | works in editor UI | computer | Modifier rng |
| 4 | Generate Scale-Free Graph (GEN) | Preferential attachment graph. Phyllotaxis or random layout. Marks top hubs. | `trans_generate_scale_free.gd:84-149` | node_count 50, initial_clique_size 3, attachment_edges 2, degree_power 1.0, layout_mode 0, hub_type "hub", mark_hub_count 3 | works in editor UI | computer | Modifier rng |
| 5 | Diffusion Aggregation (TOP) | Diffusion-limited aggregation: random walkers stick to the graph. | `trans_mutate_dla.gd:68-112` | particles 100, use_box false, gravity_bias 0.2 | works in editor UI | computer | Modifier rng |
| 6 | Prune to MST (TOP) | Keeps a minimum spanning tree (Kruskal or Prim) within a search range. | `trans_mutate_mst.gd` | algorithm true (Kruskal), search_range 2.5, target_mask 0 | works in editor UI | computer | No RNG |
| 7 | Braid Nodes (TOP) | Adds loops by linking dead ends or all nodes to near nodes. | `trans_mutate_braid.gd:56,80` | target_mode 0, target_mask 0, braid_chance 50, selection_mode 0, max_connections 1, search_range 2.5 | works in editor UI | computer | Modifier rng |
| 8 | Connect Components (TOP) | Bridges disconnected islands (nearest, random, or centroid). | `trans_mutate_connect_components.gd:113-119` | target_mask 0, connect_mode 0, edge_direction 0, max_components -1 | works in editor UI | computer | Modifier rng |
| 9 | Cellular Automata (TOP) | Grid cellular automaton that births or carves nodes. | `trans_mutate_ca.gd:51` | target_mask 0, fill_percent 55, iterations 4, carve_only true | works in editor UI | computer | Modifier rng |
| 10 | Flow Direct (TOP) | Orients edges by breadth-first depth from root to sink. | `trans_mutate_flow_direct.gd` | target_mask 0, val_root "start", val_sink "boss", key_depth "dag_depth" | works in editor UI | computer | No RNG |
| 11 | Walker Agents (TOP) | Spawns agents that carve nodes and edges as they walk. Exposes agent template settings. | `trans_mutate_walker.gd:64` | count 1, steps 15, auto_clear true, agent template settings, merge_overlaps forced true | works in editor UI | computer | Modifier rng seeds each agent. Agent UUIDs use bare `randi()` (`utils/graph_serializer.gd:231,234`), but node ids do not depend on them |
| 12 | Grow Topological Patterns (TOP) | Grows the graph by placing curated patterns at perimeter nodes, with planarity and spacing checks. See section 3. | `trans_mutate_grow_patterns.gd:101-523` | iterations 10, enforce_planarity true, max_attempts 10, orthogonal_only true, snap_to_grid true, min_node_spacing 0.0, scrub_metadata true | works in editor UI | shared: the computer grows from patterns the designer selected and weighted | Modifier rng (194, 260, 277, 323, 360) |
| 13 | Subdivide Edges (TOP) | Inserts nodes along edges. | `trans_mutate_edge_subdivide.gd:81` | subdivide_chance 50, cuts_per_edge 1, target_mask 0, direction_mode 0, new_node_type 0 | works in editor UI | computer | Modifier rng |
| 14 | Prune Leaves (TOP) | Removes degree-1 nodes. Can protect typed nodes. | `trans_mutate_prune_leaves.gd` | target_mask 0, iterations 1, protect_spawns true | works in editor UI | computer | No RNG |
| 15 | Fuse Nodes (TOP) | Merges node pairs or spatial clusters with property and duplicate policies. | `trans_mutate_fuse_nodes.gd:14,84` | selection_mode 0, target_mask 0, fusion_count 1 (min -1), position_mode 0, property_mode 0, duplicate_policy 0, preserve_self_loop false, fuse_threshold 0.5, new_id_prefix "fused" | works in editor UI | computer | Modifier rng |
| 16 | Jitter Geometry (GEO) | Moves nodes by a uniform random offset. | `trans_geo_jitter.gd:10-12,36-37` | amount 10.0 (0-150), target_mask 0 | works in editor UI | computer | Modifier rng |
| 17 | Buoyancy Relax (GEO) | Runs the buoyancy layout for a fixed number of steps. Nodes outside the mask stay fixed. | `trans_geo_relax_buoyancy.gd:11-15` | target_mask 0, iterations 60, enable_fusing false, enable_snapping false, crystallize true | works in editor UI | computer | No RNG. With fusing on, the result is order-sensitive |
| 18 | Biome Flood Fill (SEM) | Grows biome types from seed nodes by graph or spatial flood fill. A palette popup sets the biomes and speeds. | `trans_semantic_biome_fill.gd:115-181`, palette popup `pipeline_controller.gd:276` | use_spatial false, flow_mode 0, clear_previous true, protect_existing false, max_depth 0, evenly_space true, target_mask 0, seed_count 5, use_biome_*, speed_* (1-5) | works in editor UI | computer. It becomes shared with protect_existing on, because painted biomes stay | Modifier rng |
| 19 | Edge Weights from Distance (SEM) | Sets edge weight from edge length. | `trans_semantic_distance_to_edge_weights.gd` | scale_factor 1.0, weight_min 0.1, weight_max -1, target_mask 0 | works in editor UI | computer | No RNG |
| 20 | Distribute DAG Locks (SEM) | Puts locks on edges and keys on shallower nodes by depth. Does not check that each key is reachable without another lock. Lock names repeat after 6. | `trans_semantic_dag_locks.gd:146-182` | target_mask 0, num_locks 3, key_depth "dag_depth", key_lock "requires", key_item "items" | works in editor UI | computer | Modifier rng |
| 21 | Distribute Logic Gates (SEM) | Tags nodes with more than one incoming edge as AND or OR gates. | `trans_semantic_logic_gates.gd:58` | target_mask 0, prob_and_gate 0.3 | works in editor UI | computer | Modifier rng |
| - | Graph Rewrite (Grammar) | The docs describe a subgraph-isomorphism rewrite modifier with rules Edge Splitter, Boss Lock, Triangle to Hub, Organic Sprawl. The rule presets are still in `core/graph_settings.gd:203-290`, but nothing reads them. The modifier file was renamed to `trans_mutate_grow_patterns.gd` in commit ccc2275. | `Documentation/pipeline-modifiers.md:101-108`, `README.md:42` | documented but not found in code | n/a | n/a |
| - | Relax (Buoyancy / Spring) with spring strength, repulsion, ideal length | The docs describe it. The only relax modifier is Buoyancy Relax with other parameters. | `Documentation/pipeline-modifiers.md:148-154` | documented but not found in code | n/a | n/a |
| - | Jitter with X/Y offset and Gaussian option | The docs describe it. The code has one uniform `amount`. | `Documentation/pipeline-modifiers.md:142-146` | documented but not found in code | n/a | n/a |

## 3. Pattern extraction and growth

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Pattern extractor popup | Graph menu item 308. Modes: topological or semantic. Depth 1-5. Optional geometry. Runs the extractor and shows one card per pattern. | `ui/pattern_extractor_popup.gd:65,210`, `controllers/topbar_controller.gd:104,267-269` | works in editor UI | computer: the computer mines patterns from the designer's graph | No RNG |
| Pattern mining | Takes a breadth-first neighborhood around each node, computes a signature, counts how often each signature appears, and keeps the first subgraph seen per signature. | `utils/graph_pattern_extractor.gd:7-39` | works in editor UI | computer | Which example subgraph is kept depends on node order |
| Topological signature | Sorted degree sequence plus edge-record count, optionally plus rounded pairwise distances. It is invariant to node ids, but it is not unique. Different structures with the same degree sequence merge. An undirected edge counts twice. The code calls it "canonical" (lines 15, 82). | `utils/graph_pattern_extractor.gd:112-149` | works in editor UI | computer | Deterministic |
| Semantic signature | Start node type plus sorted types of its direct neighbors. Ignores depth beyond 1. | `utils/graph_pattern_extractor.gd:152-175` | works in editor UI | computer | Deterministic |
| Pattern curation cards | Each card has an "active" toggle and a weight (1-999, default is the frequency). "Apply Changes" stores the curated set in `GraphEditor.extracted_topo_patterns`. | `ui/pattern_card.gd`, `ui/pattern_extractor_popup.gd:239-270` | works in editor UI | shared: the designer selects and weights what the computer found | n/a |
| Growth from patterns | Grow Topological Patterns picks a pattern by weight, rotates it to face outward, and places it at a free perimeter node. It rejects overlaps, crossings, and spacing violations. New edges are undirected. Ignores `target_mask`. | `algorithms/transformations/trans_mutate_grow_patterns.gd:101-523`, context from `controllers/pipeline_controller.gd:325-330` | works in editor UI | shared: the computer grows from the designer's curated set, and the result is one undo step | Modifier rng. Blank seed is random |
| "Open Extractor Popup" button inside the modifier | Uses `hint_string: "button"` instead of `hint: "button"`, so it is drawn as a label. The controller handles only `btn_biome_palette`. | `trans_mutate_grow_patterns.gd:34-38`, `utils/settings_ui_builder.gd:60`, `controllers/pipeline_controller.gd:283-291` | code present but not wired to UI | n/a | n/a |
| Semantic pattern growth | Semantic patterns are stored (`core/graph_editor.gd:27`), but no modifier reads them. | `core/graph_editor.gd:27` | code present but not wired to UI | n/a | n/a |
| Pattern save to file | A file dialog is created but never opened. The save handler writes a variable that is never assigned. | `ui/pattern_extractor_popup.gd:148-155,274` | code present but not wired to UI | n/a | n/a |
| Pattern persistence | Patterns live in memory only. New Graph clears them. The graph file and the recipe do not store them. | `core/graph_editor.gd:959-960`, `utils/graph_serializer.gd:639-657` | works in editor UI (session only) | n/a | A recipe with Grow Patterns cannot be replayed from files alone |

## 4. Agents

All agent features act on the abstract graph, not on the raster grid. The simulation loop runs from the top bar (`controllers/topbar_controller.gd:334,358`).

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Simulation loop | Steps all agents in a `GraphRecorder` sandbox and commits one undoable batch per step. Reset rewinds agents and restores looted items. | `core/agent_simulation/simulation.gd:16-74,107-157` | editor-only simulation | computer: runs after the designer presses Play or Step | Uses each agent's RNG |
| AgentWalker | Agent core: identity, state, history, inventory, behaviour selection, serialization. Template: agent_seed, global_behavior, movement_algo, use_geometric_fc, use_zone_constraints, branching_prob, destructive_backtrack, target_node, active, steps 15, snap_to_grid, auto_paint, paint_target, paint_field, paint_value. | `core/agent_simulation/agent_walker.gd:113-135,184-267,301-310,437-546` | editor-only simulation | computer | Seed: `agent_seed`. A new agent starts from Godot's default state. Reset reapplies the seed. Loading an agent mid-run reseeds it (233-234). A string seed set in the inspector is assigned to an int field without hashing (`inspector_agent.gd:316`, `cmd_set_property.gd:56-57`). The effect is not confirmed |
| Behaviour: Hold | Does nothing. | `core/agent_simulation/Behaviours/behaviours_standard.gd:7-12` | editor-only simulation | designer | none |
| Behaviour: Wander | Random walk to neighbors. Jumps back along its path with probability branching_prob. Obeys zones, ignores locks. | `behaviours_standard.gd:17-54` | editor-only simulation | computer | Agent RNG |
| Behaviour: Grow | Builds a node at a random free 4-neighbor offset and links it. Can merge overlaps and backtrack. Parameters: branching_prob, use_geometric_fc, snap_to_grid. | `Behaviours/behaviour_grow.gd:4-55` | editor-only simulation | computer | Agent RNG |
| Behaviour: Seek | Follows a path to target_node. Checks zones, ignores edge locks. Parameters: target_node, movement_algo. | `behaviours_standard.gd:59-90` | editor-only simulation | computer | Deterministic, except with the Random pathfinder |
| Behaviour: Maze Generator | Randomized depth-first or Prim-style maze growth. Auto-paints new nodes. Rejects moves that leave a neighbor with one exit. Parameters: branching_prob, geometric check, zone check, destructive_backtrack. | `Behaviours/behaviour_maze_gen.gd:42-48,66-68,95-98,154,185-194` | editor-only simulation | computer | Agent RNG |
| Behaviour: Solve DAG | Depth-first search with shuffled frontier. Picks up items, obeys `requires` locks and AND gates, retries locked edges after inventory changes. Wins at a "boss" node. Failure also sets `is_finished`. | `Behaviours/behaviour_solver.gd:273-279,330-332,353-366,382-387` | editor-only simulation | computer | Agent RNG |
| Behaviour: Player Controlled | Moves to the clicked neighbor through an open or unlockable edge, then picks up items. Driven by the Control tool. | `Behaviours/behaviour_manual.gd`, `graph_tools/graph_tool_control.gd:116` | editor-only simulation | designer | none |
| Behaviour: Diagnostic | Debug behaviour. `_refresh_brain` never selects it. | `behaviours_standard.gd:95-122` | code present but not wired to UI | n/a | n/a |
| Capability: Motor | Moves the agent and records steps and history. Warp moves without history. | `core/agent_simulation/capabilities/cap_motor.gd` | editor-only simulation | computer | none |
| Capability: Painter | Sets a node type or property, or an edge property, as the agent moves. | `capabilities/cap_painter.gd` | editor-only simulation | computer | none |
| Capability: Builder | Checks zone rules and creates or merges a node and links it. | `capabilities/cap_builder.gd` | editor-only simulation | computer | none |
| Capability: Inventory | Holds keys, checks edge `requires`, takes node `items`, restores them on reset. | `capabilities/cap_inventory.gd` | editor-only simulation | computer | none |
| Pathfinder: Random walk | Random walk with max_steps 500, vibrate and backtrack options. | `algorithms/pathfinding/pathfinder_random.gd` | editor-only simulation | computer | Unseeded: `pick_random()` at lines 69, 73, 101 |
| Pathfinders: BFS, DFS, A*, Dijkstra | Graph search. Only A* and Dijkstra use `get_travel_cost`. A* heuristic is euclidean distance times 0.1 times heuristic_scale. None of them checks locks. | `algorithms/pathfinding/pathfinder_bfs.gd`, `pathfinder_dfs.gd`, `pathfinder_a_star.gd`, `pathfinder_dijkstra.gd`, `core/agent_simulation/agent_navigator.gd:47-54` | editor-only simulation | computer | Deterministic |
| Pathfinder settings popup | Stores heuristic weight, vibrate, backtrack, max_steps. The navigator calls `set_options`, which no strategy defines. The values never take effect. | `controllers/inspector/inspector_agent.gd` (`_open_algo_popup`), `core/agent_simulation/agent_navigator.gd:38-39` | code present but not wired to UI | n/a | n/a |
| Agent spawner, control tool, inspector, agent commands | Create, select, delete, and edit agents. Undo of an update also rewinds inventory. | `graph_tools/graph_tool_spawner.gd:111,339-356`, `graph_tools/graph_tool_control.gd`, `controllers/inspector/inspector_agent.gd`, `commands/cmd_add_agent.gd`, `cmd_remove_agent.gd`, `cmd_update_agent.gd` | works in editor UI | designer | n/a |
| Solver debug overlay | Draws the solver frontier and state on the graph. Toggled from the Agents menu. | `behaviour_solver.gd:243-252`, `core/graph_renderer.gd:405-408`, `controllers/topbar_controller.gd:127-129` | works in editor UI | computer | n/a |
| Simulation context parameters | `AgentController.sim_params` exist, but `simulation.gd:45` passes no context, so they are unused. | `controllers/agent_controller.gd`, `core/agent_simulation/simulation.gd:45` | code present but not wired to UI | n/a | n/a |

## 5. Analysis and experiments

The Analysis panel calls `GraphMetrics.generate_report` (`controllers/analysis_controller.gd:144`, `utils/graph_metrics.gd:53-106`). Basic metrics default to on. Heavy metrics default to off and have `force_exact` and iteration limits (`graph_metrics.gd:8-46`). All metrics treat the graph as undirected, but `get_neighbors` returns out-neighbors (`core/graph.gd:216`). On one-way graphs, degrees are out-degrees. Every metric row has initiative "computer", because the designer only picks which metrics run.

| Feature | What it computes | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Analysis panel | Runs the report, can cancel, links "(Select)" entries to the nodes and edges behind a metric. | `controllers/analysis_controller.gd:144,194-227,276-295` | works in editor UI | computer | n/a |
| Metric: size and density | node_count, edge_count (unique pairs), density = E / (N(N-1)/2) | `utils/graph_metrics.gd:129-173` | works in editor UI | computer | Deterministic |
| Metric: room shape counts | Counts of disconnected nodes, dead ends, corridors, intersections | `utils/graph_metrics.gd:129-173` | works in editor UI | computer | Deterministic |
| Metric: connected components | Number of components | `utils/graph_metrics.gd:175` | works in editor UI | computer | Deterministic |
| Metric: cyclomatic complexity | E - N + C | `utils/graph_metrics.gd:111-127` | works in editor UI | computer | Deterministic |
| Metric: articulation points and bridges | Tarjan's algorithm | `utils/graph_metrics.gd:195-291` | works in editor UI | computer | Deterministic |
| Metric: betweenness | max and average betweenness, hub node id (Brandes) | `utils/graph_metrics.gd:293-360` | works in editor UI | computer | Deterministic |
| Metric: k-core | graph degeneracy and max core size | `utils/graph_metrics.gd:362-443` | works in editor UI | computer | Deterministic |
| Metric: spatial | spatial cells used, average nodes per cell, bounds, area | `utils/graph_metrics.gd:447-465` | works in editor UI | computer | Deterministic |
| Metric: agent counts | spawned, finished, steps, rates. "Finished" also counts agents that ran out of steps and solver failures. | `utils/graph_metrics.gd:468-491`, tooltip `controllers/analysis_controller.gd:87` | works in editor UI | computer | Deterministic |
| Metric: zone counts | zone statistics | `utils/graph_metrics.gd:495-511` | works in editor UI | computer | Deterministic |
| Metric: degree entropy | Shannon entropy of the degree distribution, in bits | `algorithms/analysis/analysis_entropy.gd` | works in editor UI | computer | Deterministic |
| Metric: spectral | Fiedler value and bisection sizes by power iteration | `algorithms/analysis/analysis_spectral.gd` | works in editor UI | computer | Unseeded: start vector `randf_range` (line 69). Results can vary between runs |
| Metric: Markov flow | Absorbing chain at nodes of degree 1 or less. average_expected_steps, max_expected_visits, flow_bottleneck_id | `algorithms/analysis/analysis_markov.gd` | works in editor UI | computer | Deterministic |
| Metric: planarity | Euler and bipartite bounds, biconnected components, embedding test | `algorithms/analysis/analysis_planarity.gd` | works in editor UI | computer | Deterministic |
| Metric: tangles and treewidth | Greedy min-degree bound, exact branch and bound for N up to 63 | `algorithms/analysis/analysis_tangles.gd`, `graph_metrics.gd:16-17,572` | works in editor UI | computer | Deterministic |
| Metric: chromatic number | Welsh-Powell bound, then branch and bound | `algorithms/analysis/analysis_chromatic.gd` | works in editor UI | computer | Deterministic |
| Metric: longest path | Backtracking search. Returns an approximation on timeout. | `algorithms/analysis/analysis_longest_path.gd` | works in editor UI | computer | Deterministic, but the timeout result depends on the limit |
| Metric: Eulerian | Degree parity and Hierholzer. Edge count halving is wrong on one-way graphs. | `algorithms/analysis/analysis_eulerian.gd` | works in editor UI | computer | Deterministic |
| Metric: Louvain communities | Only the first local-move phase, up to 100 iterations. Not the full multi-level method. | `algorithms/analysis/analysis_louvain.gd` | works in editor UI | computer | Deterministic |
| Analysis report export | Saves the report as JSON or copies JSON to the clipboard. | `controllers/analysis_controller.gd:315-322` | works in editor UI | designer | n/a |
| Analysis export to TXT or CSV | The README says the analysis report exports to TXT and CSV. Only JSON exists for analysis. The raster report (section 11) exports TXT. | `README.md:93` | documented but not found in code | n/a | n/a |
| Experiment tab | Loads a pipeline recipe, builds sweep rows (fixed or min/max/step for numbers, checklist for enums), warns above 1000 runs, shows a results table. | `controllers/experiment_controller.gd:87-147`, `utils/experiment_builder.gd:70-110` | works in editor UI | computer: the designer defines the sweep | Seeds are strings and cannot be swept. No repeat count |
| Experiment runner | Runs each parameter combination on a fresh graph on a thread pool (cores minus 2), then integrity repair, then graph metrics. It never runs the rasterizer, the validator, or the agent simulation. | `utils/experiment_runner.gd:48-99,131-250` | works in editor UI | computer | Blank modifier seeds randomize each run. Grow Patterns does nothing here because the context lacks `extracted_topo_patterns` (line 63) |
| Experiment CSV export | Writes Run_ID, Param_*, Metric_*. Header comes from the first row. | `utils/graph_serializer.gd:603-633`, `controllers/experiment_controller.gd:460` | works in editor UI | designer | n/a |
| Experiment replay | Double-click a row to rebuild that graph in the editor. Sets no pipeline context. | `controllers/experiment_controller.gd:474-523` | works in editor UI | shared: the designer picks a computed variant and continues editing it | Blank-seed runs re-randomize, so a replay can differ from the row |
| Seed sweeps | README promises sweeps "with reproducible seeds". Seeds cannot be swept. | `README.md:16`, `utils/experiment_builder.gd:70-110` | documented but not found in code | n/a | n/a |

## 6. Rasterizer passes

The rasterizer runs in this order (`realizer/core/graph_realizer.gd:128-181`). All passes are static functions on `RefCounted` classes. Every pass is reached from the Generator tab "Rasterize" button (`controllers/realizer_controller.gd:165-174`). Every pass is "computer" initiative: the designer authors the graph, content, and parameters, and the pass decides the cells. Parameter defaults below are code defaults. Some UI defaults differ (room radius max 4 in UI and 3 in code, merge tolerance 0.8 and 1.2).

| Order | Pass | What it does | Evidence | Parameters (code default) | Status | Initiative | Determinism |
|---|---|---|---|---|---|---|---|
| 0 | Rasterize and threading | Builds the recipe, computes shopping lists, runs `realize` on a thread, emits a snapshot after each pass. | `realizer/core/realizer_execution_manager.gd:35-80`, `graph_realizer.gd:112-126` | grid_scale (UI 25), padding (UI 15), realizer_seed (UI "research_01") | works in editor UI | computer | Seed: realizer_seed. Missing seed falls back to "default_realizer" in rooms and routing and to "default" elsewhere |
| 0 | DistributionEngine | Resolves room decks and spawn decks into a per-node "shopping list". Per-room or per-biome scope, fixed quota or density, weighted split. Density uses estimated areas, not real floor counts. | `realizer/core/distribution_engine.gd:7-178` | scope, mode, quota_min, quota_max, density, weight, min_dist, max_dist, symmetry, clump_chance, clump_max | works in editor UI | computer | Seeded (`_distribution` suffix, per-room seeds). Own Fisher-Yates shuffle. Decks are read from `user://settings.cfg` unless injected |
| 1 | RoomAllocator | Stamps each node as a room: forced custom room, custom room from the list, or a square, circle, or triangle preset. Custom rooms get optional 3x3 WFC socket fill, doorway capacity check, rotation scoring, overlap rejection. Merges same-type rooms with bridges. | `realizer/core/room_allocator.gd:4-430` | room_radius_min 2, room_radius_max 3, per-node room_radius, enable_room_merging true, room_merge_tolerance 1.2, enable_wfc_decorations true, custom_rooms, wfc_modules, biomes | works in editor UI | computer | Per-node seed from realizer_seed and node id (58). Sorted node ids. No unseeded calls |
| 2 | EdgeRouter | Carves corridors with A*. Custom-room walls are solid except doorways. Organic or L-shaped routing, corridor thickness, diagonal pinch fix. | `realizer/core/edge_router.gd:4-327` | routing_mode 0, allow_diagonal_corridors false, corridor_thickness 1, room_radius_max 4, biomes | works in editor UI | computer | Seed `_routing` only breaks ties (215, 228). Order-sensitive: edges are routed in `edge_store` insertion order and each path changes A* weights. An empty path is skipped silently (235) |
| 3 | CellularSmoother | 8-neighbor cellular automaton with per-biome rules. Corridor and custom-room cells are immune. | `realizer/core/cellular_smoother.gd:4-158` | ca_iterations 0 (off), ca_survive_min 4, ca_birth_min 5 | works in editor UI | computer | No RNG |
| 4 | PathEroder | Turns non-core corridor cells to void where simplex noise is below a threshold. | `realizer/core/path_eroder.gd:4-51` | corridor_erosion 0.0 (off), corridor_erosion_scale 0.1 | works in editor UI | computer | Noise seed from realizer_seed (`_erosion`) |
| 5 | ZoneDecorator | At biome seams, voids cells, places doors, or places fringe entities, based on biome interaction rules. | `realizer/core/zone_decorator.gd:4-110` | path_style, seam_style per biome pair, read from disk (`ConfigManager.load_biome_interactions`) | works in editor UI | computer | No RNG. Depends on `user://settings.cfg` |
| 6 | DistanceMapper | Multi-source breadth-first distance from every non-walkable cell. Always recomputes the whole grid. | `realizer/core/distance_mapper.gd:4-42` | none | works in editor UI | computer | Deterministic |
| 7 | StructurePlacer | Stamps a custom room's own structures, then places structures from the shopping list. Avoids corridor and reserved cells, matches floor type, respects distance band, symmetry, `face_path`. | `realizer/core/structure_placer.gd:4-289` | structure definitions from disk: footprint, rotation, face_path, is_solid | works in editor UI | computer | Seeded (`_structure`, per node). Node shuffle starts from `graph.nodes` insertion order |
| 8 | ProgressionSolver | Region mapping, start and end placement, lock and key distribution, report. See section 8. | `realizer/core/progression/progression_solver.gd:4-28` | see section 8 | works in editor UI | computer | Seeded (`_progression`) |
| 9 | EntityScatterer | Flood-fills reachable floor, then places one instance or clump per shopping-list item, with distance band, symmetry, and clumping. | `realizer/core/entity_scatterer.gd:4-243` | scatter sets from disk. Item fields min_dist, max_dist, symmetry, clump_chance 0, clump_max 3 | works in editor UI | computer | Seeded (`_scatter`, per node). Unseeded: `available_placements.shuffle()` at line 143. Scatter positions are not reproducible from the seed |
| 10 | TriggerPlacer | Places local triggers (mode 1) by priority: exact node, mask nodes, then biome, topology role, and minimum depth filters. Cell rules: wall affinity, clearance, with fallback. | `realizer/core/trigger_placer.gd:4-199` | per trigger: max_uses, max_instances, exact_node_id, confine_to_mask, pref_biome, pref_topology, min_depth, wall_affinity, require_clearance | works in editor UI | shared: the designer scopes the allowed area, the computer picks the cell | Seeded (`_triggers`). A trigger used once never respawns, because line 60 skips any id in `consumed_triggers`. `max_uses` above 1 has no effect on respawn |
| 11 | WallGenerator | Seals unused custom-room doorways (counted) and turns void next to floor into biome walls. | `realizer/core/wall_generator.gd:4-132` | semantic wall map | works in editor UI | computer | No RNG |
| 12 | TexturalWFCPass | Overlapping wave function collapse (WFC) texture per biome on floor cells without an atlas override. Surviving cells act as fixed pixels after a partial regeneration. | `realizer/core/textural_wfc_pass.gd:4-151` | n_size 3, `seamless` false, wall_aware true, rotations false, reflections false, base_fill 1, fallback_mode 0, fallback_atlas, sample grid 10x10 | works in editor UI | computer | Seeded (`_textural_wfc`). Never increments `metric_wfc_contradictions` |
| 13 | Headless validation | Runs the validator to the end and stores analytics in the report. See section 10. | `realizer/core/graph_realizer.gd:179-181` | none | works in editor UI | computer | Deterministic |
| helper | WFCSolver | Lowest-entropy collapse with weights. No backtracking: a contradiction returns a partial result. | `realizer/core/wfc_solver.gd:11-280` | modules, step_size 3, fixed pixels | works in editor UI | computer | Uses the caller's RNG |
| helper | WFCPatternExtractor | Builds weighted N x N patterns from a sample, with optional symmetry. | `realizer/core/wfc_pattern_extractor.gd:9` | n, symmetry, base_fill | works in editor UI | computer | Deterministic |
| helper | TileMapAdapter | Paints a grid onto a Godot TileMapLayer with autotiling or fixed atlas tiles. | `realizer/core/tilemap_adapter.gd:4`, called at `controllers/realizer_controller.gd:579` | mapping | works in editor UI | computer | Deterministic |
| - | Room shape ratios | `ratio_square`, `ratio_circle`, `ratio_triangle` pass through biome overrides, but no pass reads them. | `realizer/ui/realizer_config_manager.gd:150` | ratio_* | code present but not wired to UI | n/a | n/a |
| - | "Cellular blob" room presets | The docs list them. Only square, circle, triangle exist. | `Documentation/custom-rooms.md`, `realizer/core/room_allocator.gd:326-328` | n/a | documented but not found in code | n/a | n/a |
| - | Corridors routed around solid structures | The docs say A* avoids solid structures. Structures are placed after routing. | `Documentation/structures-scatter.md`, `graph_realizer.gd:141-156` | n/a | documented but not found in code | n/a | n/a |

## 7. Custom content designers

All designers are created in `RealizerConfigManager.setup` (`realizer/ui/realizer_config_manager.gd:39-84`) and opened from Generator tab buttons (`handle_interaction`, lines 86-104). Content is stored in one file, `user://settings.cfg` (`utils/config_manager.gd:4`). Every designer is "designer" initiative for authoring. The computer then places the content under the authored constraints.

| Feature | What the designer authors | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Custom Room Designer | Floor and wall brushes (generic or exact tile), doorways, anchor, reserved mask, embedded structures and entities, 3x3 WFC sockets. Save checks that doors are reserved, reserved cells sit on floor, a breadth-first search connects all doors, and sockets avoid reserved cells. | `realizer/ui/custom_room_designer_popup.gd:257-270,764-822` | works in editor UI | designer | Room ids use bare `randi()` (245, 742), ids only |
| Biome Designer | Room shape, routing, WFC palette, room deck and spawn deck trees per biome. | `realizer/ui/biome_designer_popup.gd:171,529-705` | works in editor UI | designer | Ids use bare `randi()` (572), ids only |
| Biome Interaction designer | Seam style and path style per biome pair. | `realizer/ui/biome_interaction_popup.gd` | works in editor UI | designer | n/a |
| Structure Designer | Footprint, rotation, face_path, is_solid, front direction, sprite. | `realizer/ui/structure_designer_popup.gd:241-251` | works in editor UI | designer | n/a |
| Scatter Designer | Scatter set name, color, sprite, spawn mode, density, fixed quantity. | `realizer/ui/scatter_designer_popup.gd` | works in editor UI | designer | n/a |
| WFC Module Designer | 3x3 modules with weight (default 10) and edge rules for custom-room sockets. | `realizer/ui/wfc_module_designer_popup.gd:221` | works in editor UI | designer | n/a |
| Tile WFC Designer | Sample canvas and options for the textural WFC. Live preview with test shapes and fixed-pixel brushes. A full contradiction shows red. | `realizer/ui/tile_wfc_designer_popup.gd:600-662` | works in editor UI | shared: the designer paints a sample and fixed pixels, the computer previews a solution, the designer revises the sample | Preview seed increments on each click |
| Tile Mapping | Spritesheet, tile size, category to atlas mapping, pixel painter, procedural color flag, Save PNG. | `realizer/ui/tilemap_popup.gd`, `realizer/ui/realizer_overlay_renderer.gd:73` | works in editor UI | designer | n/a |
| Cosine Palette Editor | Cosine palette for biome tints. "Randomize" uses an unseeded local RNG. | `realizer/ui/cosine_palette_editor.gd:86-96` | works in editor UI | designer | Cosmetic only |
| Trigger Designer | Same popup as the biome designer in trigger mode. Sets max_uses, seed override, placement filters, layer toggles, and biome and deck overrides for the regeneration. | `realizer/ui/biome_designer_popup.gd:262-353` | works in editor UI | designer | "Seed Override (Empty = Random)" label (315): no code draws a random seed for an empty value |
| Profile export and import | Copies the whole `settings.cfg`. | `utils/config_manager.gd:74-89`, `controllers/topbar_controller.gd:185,200`, sample `graph-tools/Saved_Presets/config presets/config_1.cfg` | works in editor UI | designer | Not confirmed: whether cached data reloads after import without restart |

## 8. Progression

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Region mapper | Splits the walkable grid into regions and portals (door cells). Builds region adjacency. Records surviving keys and locks for partial regeneration ("archaeology pass"). | `realizer/core/progression/progression_region_mapper.gd:4-159` | works in editor UI | computer | Deterministic |
| Start and end placement | Picks start and end regions by preferred biome, leaf or cycle role, and depth. Honors nodes the designer forced with `is_forced_start` and `is_forced_end`. Recovers archived positions after a wipe. | `progression/progression_pathing_analyst.gd:38-246,274-414`, spawn and exit buttons `controllers/realizer_controller.gd:482-532` | works in editor UI | shared: the designer can pin spawn and exit nodes, the computer places the rest | Seeded |
| Lock and key distribution | Expands a frontier from the start region. Locks portals with probability lock_chance up to max_locks. Drops each new key in a region that is already reachable and passes a cycle check. Supports vaults, colored or tiered keys, finale locks, and shortcuts (controlled sequence breaks). When no region fits, it falls back to the start region or an "emergency" drop. | `progression/progression_locker.gd:4-579` | works in editor UI | computer | Seeded (`_progression`) |
| Progression parameters | Lock parameters: progression_enabled true, lock_chance 0.4, max_locks 0 (no cap), max_vaults 2, style_ratio 0.5. Shortcut parameters: shortcut_min 0, shortcut_max 2, sequence_break_limit 2. Placement parameters: main_path_key_stash true, non_terminal_vaults false, preferred_start "Any", preferred_end "Any". | `progression_locker.gd:84-92`, `progression_pathing_analyst.gd:38-39`, `realizer/ui/rasterizer_views/generator_tab_view.gd` | works in editor UI | computer | n/a |
| Progression triggers (withheld key) | A trigger in mode 2 replaces a key. The locker places the trigger instead of the key. After the trigger was used, a later run drops a "Temporal Key" in a forward region. The key region is chosen from all empty forward regions, not only the regenerated ones. | `progression_locker.gd:127-140,359-363,403-484` | editor-only simulation | shared: the designer defines the trigger and its scope, the computer decides where it goes and where the key appears | Seeded |
| Player wake rule | During a partial regeneration, no lock is placed between the start and the validator's current region. | `progression_locker.gd:27-48,263-276` | editor-only simulation | computer | Seeded |
| Progression report builder | Builds region, lock, key lists and stats: leaves, corridors, hubs, multi-way doors, empty regions, avg_backtrack, lock and key counts, max_depth, area_count, spine_length, placement methods. | `progression/progression_report_builder.gd:4-181` | works in editor UI | computer | Deterministic |

## 9. Partial regeneration and triggers

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Regenerate Selection | Re-rasterizes the selected nodes and edges on top of the previous grid. Requires a previous full run. | `controllers/realizer_controller.gd:320-341`, button `realizer/ui/rasterizer_views/generator_tab_view.gd:35` | works in editor UI | shared: the designer scopes the change by selection and layer toggles, and the computer refills it. No undo: going back needs a full rasterization | Same seed and same graph give the same rooms, because room seeds are per node. Scatter is not reproducible (pass 9) |
| Infection expansion | Adds edges incident to selected nodes, then nodes and edges that share cells with them, then edges of those nodes. | `controllers/realizer_controller.gd:202-232`, `realizer/core/dynamic_regen_utils.gd:7-29` | works in editor UI | computer | Deterministic |
| Dirty rectangle | Bounding box of the old cells of the targets, plus 15 cells around each target node's current position, plus 4 cells of padding. | `realizer/core/dynamic_regen_utils.gd:34-84` | works in editor UI | computer | Deterministic |
| Wipe map and carve | Wipes cells in the rectangle that no non-target node or edge owns, plus all target-owned cells. Per-layer toggles decide what is wiped: geometry, progression, structures, entities, textures. | `realizer/core/dynamic_regen_utils.gd:91-182`, toggles `generator_tab_view.gd:48-56` | works in editor UI | shared: the designer picks layers, the computer decides cells | Deterministic |
| Scoped passes | Room allocator, edge router, structure placer, and entity scatterer skip non-target nodes or edges. Smoother, eroder, zone decorator, and wall generator limit work to the rectangle. Distance mapper and progression run on the whole grid. Corridor carving is not clipped to the rectangle. | `room_allocator.gd:16-17,99,347`, `edge_router.gd:9-10,84,144-153`, `structure_placer.gd:27-32`, `entity_scatterer.gd:47-53`, `cellular_smoother.gd:86`, `path_eroder.gd:15-20`, `zone_decorator.gd:18`, `wall_generator.gd:31,100`, `distance_mapper.gd:4-42`, `progression_locker.gd` (no rectangle check) | works in editor UI | computer | See passes |
| Preview Affected Tiles | Draws the wipe map (red) and protected cells (green) and the rectangle before regeneration. | `controllers/realizer_controller.gd:343-363`, `realizer/ui/realizer_overlay_renderer.gd:436-461` | works in editor UI | shared: the designer sees the scope before committing | Deterministic |
| Trigger list | Create, rename, delete triggers. Modes: Off (0), Local (1), Progression (2). Saved to the settings file. | `realizer/ui/rasterizer_views/triggers_tab_view.gd`, `controllers/realizer_controller.gd:620-664`, `utils/config_manager.gd:666-680` | works in editor UI | designer | Trigger ids from Unix time |
| Trigger mask | The designer selects the target nodes and edges in the graph editor. | `controllers/realizer_controller.gd:649-664`, `GraphEditor.start_trigger_masking` | works in editor UI | designer | n/a |
| Trigger test | Runs the trigger's partial regeneration with its overrides from the Triggers tab. | `controllers/realizer_controller.gd:666-682` | works in editor UI | shared: designer-scoped regeneration | As Regenerate Selection |
| Trigger hit during validation | When the validator reaches a trigger, the thread pauses and the controller runs the trigger's regeneration. | `realizer/core/realizer_execution_manager.gd:243-248`, `controllers/realizer_controller.gd:463-468` | editor-only simulation | computer: fires on its own, but see the next row | As Regenerate Selection |
| Regeneration confirmation dialog | In "Warn & Pause" mode, a dialog asks to regenerate or ignore. An overlap of the rectangle with explored cells adds a warning. "Auto-Accept" skips it. "Ignore" makes the validator walk over triggers. The dialog also opens for "Regenerate Selection" in Warn mode, with trigger wording. | `controllers/realizer_controller.gd:284-318`, `realizer/ui/rasterizer_views/validation_tab_view.gd:154-159` | editor-only simulation | shared: the computer proposes a scoped change at a trigger, the designer accepts or rejects it | n/a |
| Temporal state carry-over | If the validator is running, the regeneration receives its inventory, trigger use counts, and anchor cell. The locker and multi-point validation use them. | `controllers/realizer_controller.gd:280-281`, `realizer/core/generation_validator.gd:318-334`, `progression_locker.gd:27,129` | editor-only simulation | computer | Deterministic |
| Runtime regeneration in a game | The docs say triggers regenerate the dungeon "during gameplay" and "in real-time". The export has no graph, recipe, or trigger definitions, and the demo game has no regeneration code. | `Documentation/triggers.md:3`, `Documentation/rasterizer.md:79`, `README.md:78`, `realizer/core/raster_exporter.gd:10-156`, `test-demo/graph-tools-demo-game/scripts/*.gd` | documented but not found in code | n/a | n/a |

## 10. Validator

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Flood-fill validator | Breadth-first walk from the start cell. Picks up keys (keys are never used up), opens matching doors, queues locked doors until the key is found. Solid structures block cells. Finishes at the exit, or explores the whole grid with "Full Grid Exploration". | `realizer/core/generation_validator.gd:40-58,160-291,345-375,407-425` | editor-only simulation | computer | Deterministic |
| Interactive playback | Play, pause, step, fast-forward, tick speed, tiles per step, constant speed, live visualization. | `realizer/ui/rasterizer_views/validation_tab_view.gd`, `realizer/core/realizer_execution_manager.gd:157-262`, `controllers/realizer_controller.gd:130-156` | editor-only simulation | computer: the designer controls playback | Deterministic |
| Stop and Clear button | Emits `stop_requested`, but no code connects it. `_on_validation_stop_requested` exists but is never called. | `validation_tab_view.gd:9,65`, `controllers/realizer_controller.gd:470` | code present but not wired to UI | n/a | n/a |
| Delay doors mode | "Exhaustive Exploration": opens doors and fires triggers only after the reachable area is exhausted. | `generation_validator.gd:174-212,240-243,269-272` | editor-only simulation | computer | Deterministic |
| Headless validation | Runs inside every rasterization and stores analytics in the report. | `realizer/core/graph_realizer.gd:179-181` | works in editor UI | computer | Deterministic |
| Multi-point validation | After each rasterization, runs the validator from the spawn, from the temporal anchor, and from every consumed trigger position, with the carried inventory. | `realizer/core/realizer_execution_manager.gd:92-138` | works in editor UI | computer | Deterministic |
| Checkpoints and memory | Start validation from a surviving trigger or anchor, with or without the carried temporal state. | `controllers/realizer_controller.gd:396-435`, `validation_tab_view.gd:272-283` | editor-only simulation | designer: picks the checkpoint | Deterministic |
| World update after regeneration | Swaps in the new grid mid-run. Keeps visited cells outside the rectangle that are still walkable, rebuilds the frontier, drops pending doors and triggers inside the rectangle. | `generation_validator.gd:63-155`, `realizer_execution_manager.gd:190-234` | editor-only simulation | computer | Deterministic |
| Re-explore mode ("Amnesia") | After regeneration, clears the explored area but keeps the inventory and trigger counts, and restarts from the last trigger cell or last surviving cell. | `generation_validator.gd:83-125`, `validation_tab_view.gd:143-145` | editor-only simulation | computer | Deterministic |
| Analytics | is_playable, total_walkable, reachable_walkable, coverage_percent, keys_collected, keys_missed, permanently_locked, unreachable_entities. | `generation_validator.gd:378-405` | works in editor UI | computer | Deterministic |
| Validator visualizer | Paints visited cells and the frontier over the map. | `realizer/core/validator_visualizer.gd` | works in editor UI | computer | n/a |

## 11. Inspection and timeline

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Rasterization timeline | One button per snapshot, with step name and duration. Autoplay. Selecting a step repaints the map from that snapshot and stops the validator. | `realizer/ui/rasterizer_views/timeline_tab_view.gd:109-194`, `controllers/realizer_controller.gd:366-375,560-591` | works in editor UI | designer: inspects | Durations include a 150 ms sleep per step (`graph_realizer.gd:126`) |
| Report tab | Generation metadata, validation analytics (one block per checkpoint), progression maps and metrics. Copy and export as TXT. | `realizer/ui/rasterizer_views/report_tab_view.gd:75-404` | works in editor UI | designer: inspects | `failed_routes` is always 0: nothing writes `metric_failed_routes` (`graph_realizer.gd:198`) |
| Overlays | Entities, structures, locks and keys, temporal markers, a "ghost web" from each lock to its keys, regen preview. | `realizer/ui/realizer_overlay_renderer.gd` | works in editor UI | designer: inspects | n/a |
| Tooltips | Hover shows biome, floor or wall, region id. Shift shows more. | `realizer/ui/realizer_tooltip_manager.gd` | works in editor UI | designer: inspects | n/a |
| Map image export | Exports the painted tile map as an image in chunks. | `utils/map_exporter.gd:7-101`, `controllers/realizer_controller.gd:598-615` | works in editor UI | designer | n/a |
| Validator log | Colored log lines for keys, doors, triggers, re-exploration. | `generation_validator.gd`, `controllers/realizer_controller.gd:447-461` | works in editor UI | designer: inspects | n/a |
| Graph history inspection | Only undo and redo. There is no timeline of graph edits or pipeline steps. `GraphRecorder` is a sandbox, not a history. | `core/editor/graph_history.gd`, `utils/graph_recorder.gd` | works in editor UI | designer | n/a |

## 12. Import and export

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Graph JSON save and load | Version 1.6 file with legend, schema, nodes, edges, agents, zones. No recipe, no realizer settings, no patterns. | `utils/graph_serializer.gd:6-133`, `controllers/file_controller.gd:156-260` | works in editor UI | designer | n/a |
| GraphML and GEXF | Save and load by file extension. | `utils/graph_serializer.gd:239-600`, `controllers/file_controller.gd:185-192,262-300` | works in editor UI | designer | n/a |
| Raster JSON export | Writes terrain, tile overrides, instances, collision mask, and definitions from the settings file. | `realizer/core/raster_exporter.gd:4-169`, `controllers/realizer_controller.gd:534-555` | exported to game | designer: triggers export | Collision uses `is_solid` default false. The validator uses default true (`generation_validator.gd:367`) |
| Export metrics option | `export_include_metrics` (default true) adds report `meta` (with seed and timing) and validator `analytics`. Leaves out progression stats and multi-point analytics. | `raster_exporter.gd:148-156`, `generator_tab_view.gd:43` | exported to game | designer | n/a |
| Saved assets | Sample graphs (`graph-tools/Saved_Graphs/`, including `zelda_dungeon.json`: 17 nodes, 32 directed edge records, custom rooms), pipeline presets (`Saved_Presets/*.json`), raster exports (`Saved_Layouts/`). | `graph-tools/Saved_Graphs`, `graph-tools/Saved_Presets`, `graph-tools/Saved_Layouts` | works in editor UI | n/a | n/a |

## 13. Demo game

| Feature | What it does | Evidence | Status | Initiative | Determinism |
|---|---|---|---|---|---|
| Level import | Reads one raster JSON at start. Builds terrain from the tile mapping, applies atlas overrides, builds collision. The level path is fixed in the scene. | `test-demo/graph-tools-demo-game/scripts/level_importer.gd:41-160`, `scripts/game_player.gd`, `scenes/game_player.tscn:9` | exported to game | n/a | n/a |
| Start, exit, win screen | Spawns the player at the start point. Reaching the end point shows a win screen. | `level_importer.gd:174-190`, `scripts/endpoint.gd`, `scripts/game_player.gd` | exported to game | n/a | n/a |
| Keys and doors | Spawns colored keys and doors. The matching key opens a door. | `level_importer.gd:209-242`, `scripts/key.gd`, `scripts/door.gd`, `scripts/player.gd` | exported to game | n/a | n/a |
| Structures and scatter | Maps structure and scatter instances to push boxes, enemies, or loot by matching words in the instance name. | `level_importer.gd:243-302` | exported to game | n/a | n/a |
| Triggers and regeneration | Trigger instances are ignored. There is no regeneration code. | `test-demo/graph-tools-demo-game/scripts/*.gd` (no trigger handling) | documented but not found in code | n/a | n/a |

## Counts

The counts come from the table rows above (181 rows). A row is one feature or one documented feature that is missing. The counts were made with a short Python script that reads the Status and Initiative columns of this file.

By Status:

| Status | Rows |
|---|---|
| works in editor UI | 132 |
| editor-only simulation | 26 |
| documented but not found in code | 9 |
| code present but not wired to UI | 8 |
| exported to game | 6 |

By Initiative:

| Initiative | Rows |
|---|---|
| computer | 99 |
| designer | 43 |
| shared | 16 |
| n/a (missing or unwired features) | 23 |

## Mixed-initiative summary

The 16 shared rows fall into four groups:

1. Designer-scoped regeneration of the raster. Regenerate Selection, the wipe map with layer toggles, Preview Affected Tiles, and Trigger test (`controllers/realizer_controller.gd:202-363`, `realizer/core/dynamic_regen_utils.gd`). The designer picks the scope (nodes, edges, layers). The computer expands the scope by cell overlap, wipes, and refills. The designer sees a preview first.
2. Designer-curated growth of the graph. Pattern extraction, curation cards, and Grow Topological Patterns (`utils/graph_pattern_extractor.gd`, `ui/pattern_card.gd`, `algorithms/transformations/trans_mutate_grow_patterns.gd`). The computer mines motifs from the designer's graph. The designer switches patterns on or off and sets weights. The computer grows the graph from that set.
3. Computer work on top of hand edits. This group has six features. Apply (Additive) runs on a hand-edited graph. The "affected by previous step" mask scopes a step. Buoyancy runs while the designer drags. Pinned spawn and exit nodes constrain the solver. Trigger filters scope placement. The Tile WFC preview answers sample edits (`controllers/pipeline_controller.gd:428-510`, `core/graph_editor.gd:1056-1130`, `controllers/realizer_controller.gd:482-532`, `realizer/core/trigger_placer.gd`, `realizer/ui/tile_wfc_designer_popup.gd:600-662`). Graph-side results are undoable, because they pass through `GraphRecorder` and `CmdBatch`.
4. The trigger confirmation dialog. It is the only place where the computer takes the first step. When the validator reaches a trigger, the computer proposes a scoped regeneration, and the designer accepts or rejects it (`controllers/realizer_controller.gd:284-313`, `realizer/core/realizer_execution_manager.gd:243-248`).

Limits that matter for a mixed-initiative claim:

- The computer never proposes alternatives, critiques, or suggestions on its own. A search for suggestion, recommendation, or candidate features found none.
- No feature shows several generated candidates side by side for the designer to choose from. Experiment replay comes closest: the designer can open one row of a parameter sweep in the editor (`controllers/experiment_controller.gd:474-523`).
- Raster changes have no undo. A partial regeneration replaces the previous realizer (`controllers/realizer_controller.gd:377-378`). To go back, the designer must run a full rasterization again. Scatter positions then differ, because of the unseeded shuffle in `realizer/core/entity_scatterer.gd:143`.
- The validator acts as a simulated player, not as a co-creator. It reports reachability. It does not change the level.
- The designer cannot edit the raster grid by hand. All raster changes go through the graph, the authored content, or the recipe.

Honest position. The tool is a computer-aided design environment with a procedural pipeline. In 99 of 158 rows that have an initiative, the computer decides and the designer sets parameters. The tool goes past plain parameter tuning in one well-built place: designer-scoped partial regeneration of a rasterized level, with a preview, layer toggles, carried player state, and a confirm step at triggers. Pattern curation for graph growth is a second, smaller case. The tool does not show proactive computer contributions, so "mixed-initiative co-creation" in the strong sense is not supported by the code. A defensible description is: a generator with designer-scoped, selective regeneration, where the designer constrains and the computer fills in.

## Claims at risk

Each item names the claim, where it is made, and the code evidence. They are ordered by risk to the paper.

1. Runtime regeneration in a game.
   - Claim: triggers regenerate the dungeon "during gameplay" and "in real-time" (`Documentation/triggers.md:3`). The same engine is "used by Temporal Triggers during gameplay" (`Documentation/rasterizer.md:79`). Also `README.md:78-79`.
   - Code: only the editor validator can hit a trigger (`realizer/core/realizer_execution_manager.gd:243-248`). The raster export holds no graph, recipe, or trigger definitions (`realizer/core/raster_exporter.gd:10-156`). The demo game loads one fixed file and ignores trigger instances (`test-demo/graph-tools-demo-game/scripts/level_importer.gd`, `scenes/game_player.tscn:9`). A regeneration re-runs the full pass list on a thread, and with the UI callback it sleeps 150 ms per snapshot (`realizer/core/graph_realizer.gd:126`). No timing data supports "real-time".
   - Safe wording: "in-editor, trigger-driven regeneration tested by a simulated player".

2. Locality of partial regeneration.
   - Claim: "It wipes only the tiles inside the Dirty Rect, recalculates the geometry for that localized area" (`Documentation/rasterizer.md:63`). Regeneration preserves "surrounding context" and "surrounding topology" (`README.md:75,78`).
   - Code, in favor: the wipe is limited to the rectangle plus target-owned cells (`realizer/core/dynamic_regen_utils.gd:91-135`). Four passes skip non-target nodes or edges. Four passes limit work to the rectangle (see section 9).
   - Code, against:
     - Corridor cells from a regenerated edge are written along the A* path with no rectangle check (`realizer/core/edge_router.gd:225-327`).
     - With "Rebuild Progression" on, the progression solver remaps every region of the grid. The locker can lock surviving doors outside the rectangle (`realizer/core/progression/progression_locker.gd:291-296,502`). It can drop keys in any reachable region. Neither the locker nor `spawn_marker` checks the rectangle.
     - The target set grows by cell overlap (`controllers/realizer_controller.gd:202-232`). The rectangle adds 15 cells around each moved node and 4 cells of padding (`dynamic_regen_utils.gd:64-82`).
     - The distance field is recomputed for the whole grid (`realizer/core/distance_mapper.gd`).
   - No code measures how many cells change outside the rectangle.

3. Guaranteed solvability.
   - Claim: the solver "mathematically guarantees" solvable dungeons (`Documentation/progression.md:3`). A key is "mathematically guaranteed" to drop before its lock (`progression.md:21`). The validator doc says every map is "100% playable" (`Documentation/validator.md:3`). A withheld key is "guaranteed" to spawn "inside the newly regenerated rooms" (`Documentation/triggers.md:42`). DAG Locks "guarantees" 100% solvability (`Documentation/pipeline-modifiers.md:181`). Also `README.md:74`.
   - Code:
     - The locker places keys in regions that are already reachable, with a cycle check. When no region fits, it falls back to the start region (`progression_locker.gd:397`) or an "emergency" drop (`progression_locker.gd:486-488`). `spawn_marker` can return false, and the code does not handle a second failure.
     - When the headless validator reports `is_playable = false`, the result is only stored (`realizer/core/graph_realizer.gd:179-201`). There is no retry and no rejection.
     - The temporal key goes to any empty forward region, not to the regenerated rooms (`progression_locker.gd:385-399,467-480`).
     - The validator never uses up keys (`realizer/core/generation_validator.gd:407-425`). The demo game opens any lower tier door with a higher tier key (`test-demo/graph-tools-demo-game/scripts/player.gd:37-42`). The validator needs the exact key. The two models differ.
     - Graph-level DAG Locks does not check key reachability, and lock names repeat after 6 (`algorithms/transformations/trans_semantic_dag_locks.gd:146-182`).
   - Safe wording: "constructive key placement plus a reachability check that reports failures".

4. Determinism from seeds.
   - Claim: "deterministic transformations", "reproducible seeds", "Deterministic seeds for every step", "Deterministic seeds across all systems" (`README.md:12,16,47,118`). "Everything is deterministic and seed-driven" (`Documentation/README.md:43`). "Completely deterministic" (`Documentation/pipeline.md:5`). A blank modifier seed uses "the pipeline's master seed" (`Documentation/pipeline-modifiers.md:5`).
   - Code:
     - No master seed exists. A blank modifier seed calls `rng.randomize()` (`algorithms/transformations/graph_modifier.gd:43-48`).
     - The scatter pass uses the global generator (`realizer/core/entity_scatterer.gd:143`).
     - Other unseeded calls: the random-walk pathfinder (`algorithms/pathfinding/pathfinder_random.gd:69,73,101`) and the spectral metric (`algorithms/analysis/analysis_spectral.gd:69`).
     - New agents start from the default generator state (`core/agent_simulation/agent_walker.gd:113-114`).
     - Buoyancy fusing merges thread results in arrival order (`core/physics_simulation/buoyancy_engine.gd:142,229-231`).
     - Corridor routing follows edge insertion order (`realizer/core/edge_router.gd`). Structure placement shuffles from node insertion order (`realizer/core/structure_placer.gd:19-24`).
     - Raster results depend on `user://settings.cfg` (structures, scatter sets, decks, biome interactions, see `utils/config_manager.gd:4`). The graph file and the raster export do not store that file or the recipe.
     - Experiment seeds cannot be swept (`utils/experiment_builder.gd:70-110`).
     - The trigger "Seed Override (Empty = Random)" label has no random branch (`realizer/ui/biome_designer_popup.gd:315`).
   - Safe wording: "the rasterizer derives per-pass seeds from one seed string, except for scatter placement".

5. Canonical pattern signatures.
   - Claim: the extractor generates "a Canonical Signature" (`utils/graph_pattern_extractor.gd:15`, function `_generate_canonical_signature` at line 82). The grammar doc uses "Subgraph Isomorphism" (`Documentation/pipeline-modifiers.md:102`).
   - Code: the topological signature is the sorted degree sequence plus the edge-record count, with optional rounded distances (`graph_pattern_extractor.gd:112-149`). It does not depend on node ids, but different structures can share it. They merge into one pattern, and the example kept is the first one met in node order. An undirected edge counts twice. The semantic signature ignores everything past direct neighbors (`graph_pattern_extractor.gd:152-175`). No isomorphism test exists in the code.
   - Safe wording: "a degree-sequence signature".

6. Graph Rewrite (Grammar) modifier.
   - Claim: documented with four rules (`Documentation/pipeline-modifiers.md:101-108`). Listed as "Grammar" (`README.md:42`).
   - Code: no such modifier. Unused presets remain in `core/graph_settings.gd:203-290`. Commit ccc2275 renamed the file to `trans_mutate_grow_patterns.gd`.

7. Report metrics that are candidates for paper tables.
   - `failed_routes` is always 0, because nothing writes `metric_failed_routes` (`realizer/core/graph_realizer.gd:198`).
   - `wfc_contradictions` undercounts. The room allocator is the only writer. It increments the counter only for an empty solver result (`realizer/core/room_allocator.gd:124-125`). The solver returns a partial result on a real contradiction (`realizer/core/wfc_solver.gd:110-113`). The textural pass never increments it (`textural_wfc_pass.gd:151`).
   - `time_ms` and step durations include a 150 ms sleep per snapshot (`graph_realizer.gd:126`). The docs say "microsecond execution times" (`Documentation/rasterizer.md:45`). The unit is milliseconds.
   - Agent "finished" counts include failures and agents out of steps (`controllers/analysis_controller.gd:87`).
   - Louvain is single-level (`algorithms/analysis/analysis_louvain.gd`). Graph metrics treat directed records as undirected (`core/graph.gd:216`).

8. Other documentation drift.
   - Analysis export to TXT or CSV (`README.md:93`): analysis exports JSON only.
   - Corridors routed around solid structures (`Documentation/structures-scatter.md`): structures are placed after routing.
   - "Cellular blob" room presets (`Documentation/custom-rooms.md`): not present.
   - Jitter X/Y and Gaussian, Relax (Spring) (`Documentation/pipeline-modifiers.md:142-154`): not present.
   - Pass order in `Documentation/rasterizer.md` differs from `graph_realizer.gd:140-176`.
   - Trigger "Max Uses" (`Documentation/triggers.md:50`): a used trigger is never placed again after its cell is wiped (`realizer/core/trigger_placer.gd:60`). Extra uses work only for a trigger cell that survives the wipe.
   - Agents: "Lock-and-key logic using edge requires" (`README.md:58`) holds only for Solve DAG and Player Controlled. Wander and Seek ignore locks.
   - Grow Patterns and the pattern extractor appear in no user documentation.
   - 14 linked documentation pages do not exist. Examples are `agents.md`, `analysis.md`, `experiments.md`, and `zones.md`. Five `tutorials/*.md` pages are also missing. The links are in `Documentation/README.md`, `Documentation/getting-started.md`, and `Documentation/ui-overview.md`.

## What can be measured without new features

Every item below uses code that already exists. Each one still needs a small glue script, which is not written here. Most raster measurements need one shared runner script. The runner is a GDScript file run with Godot in headless mode inside the `graph-tools` project, so that `class_name` types and `user://settings.cfg` load. The runner does five things:

- Load a graph with `GraphSerializer.deserialize` (`utils/graph_serializer.gd:61`).
- Build `params` the way `RealizerConfigManager.get_execution_params` does (`realizer/ui/realizer_config_manager.gd:133-141`), and set `realizer_seed`.
- Build the room and spawn shopping lists with `DistributionEngine.generate_shopping_lists`, as `realizer/core/realizer_execution_manager.gd:56-61` does.
- Call `GraphRealizer.new().realize(graph, params, spawn_lists)` with no callback. Without a callback, `emit` does not sleep (`realizer/core/graph_realizer.gd:113`), so `time_ms` is usable.
- Read `get_meta("progression_report")`.

| Measurement | Existing code path | Glue still needed |
|---|---|---|
| Graph expressive range of a pipeline recipe | `utils/experiment_runner.gd:48-250`, CSV from `utils/graph_serializer.gd:603-633` | A loop that writes a different `modifier_seed` into each modifier per run, because the UI cannot sweep seeds. For recipes with Grow Patterns, the loop must also pass `extracted_topo_patterns` in the context (`experiment_runner.gd:63`). |
| Graph metrics of authored graphs (for example `Saved_Graphs/zelda_dungeon.json`) | Analysis panel JSON export (`controllers/analysis_controller.gd:315-322`), `GraphMetrics.generate_report` (`utils/graph_metrics.gd:53`) | None for a few graphs. For many graphs, a headless loop that awaits `generate_report`. It needs a SceneTree because heavy metrics use threads and signals. |
| Raster playability rate and coverage over seeds | Validator `get_final_analytics` in `report.analytics` (`realizer/core/generation_validator.gd:378-405`) | The shared runner script, a seed loop, and a CSV writer for `is_playable`, `coverage_percent`, `keys_missed`, `permanently_locked`, `unreachable_entities`. |
| Progression structure over seeds | `ProgressionReportBuilder` `stats` (`realizer/core/progression/progression_report_builder.gd:122-139`) | The shared runner script and a writer for `lock_count`, `key_count`, `max_depth`, `area_count`, `spine_length`, `avg_backtrack`, leaf, corridor, and hub counts. |
| Generator diagnostics | `report.meta`: custom rooms placed and rejected, sealed doorways (`realizer/core/graph_realizer.gd:191-200`) | The shared runner script. Do not report `failed_routes` or `wfc_contradictions` (see "Claims at risk" item 7). |
| Full-run cost | `report.meta.time_ms` and `slowest_steps` | The shared runner script without a callback. Editor-run timings are inflated by the 150 ms sleep. Per-pass times need a callback that records durations without sleeping, or wall-clock timing around `realize`. |
| Reproducibility test | `realize` with the same graph, recipe, and seed | A script that runs `realize` twice and compares `grid.cells`, `grid.entities`, and `grid.cell_atlas_overrides`. The expected result: cells match, scatter entities can differ (`realizer/core/entity_scatterer.gd:143`). For the graph pipeline, run a recipe twice with all seeds set and compare the graph JSON. |
| Locality of partial regeneration | `realize(..., old_realizer)` (`graph_realizer.gd:76-105`), `DynamicRegenUtils.get_dirty_rect` and `get_wipe_map` (`realizer/core/dynamic_regen_utils.gd:34-135`) | A script that runs a full `realize` (R0), picks targets, and repeats the three expansion steps of `_calculate_infected_topology` (`controllers/realizer_controller.gd:202-232`). The method is on a Node controller, so the 30 lines must be copied. The script then sets `regen_dirty_rect`, `regen_target_nodes`, `regen_target_edges`, runs `realize` with R0 (R1), and diffs R0 and R1. Report changed cells and entities inside the rectangle, inside the wipe map, and outside both. Repeat with each layer toggle. |
| Partial versus full regeneration cost | `report.meta.time_ms` for both runs | Same script as locality, without a callback. |
| Playability after regeneration, with player state | `GenerationValidator.step`, `get_temporal_snapshot`, `load_temporal_state`, `update_world` (`generation_validator.gd:63-334`), multi-point logic in `realizer_execution_manager.gd:92-138` | A script that steps a validator on R0 until `hit_trigger` is set. It takes the temporal snapshot and puts it in `params.temporal_state`. It regenerates, calls `update_world` with the rectangle, and runs to the end. Record `is_playable`, kept inventory, and coverage. The multi-point block is on a Node, so its loop must be copied (about 40 lines). |
| Metrics from exported levels | Raster JSON with `export_include_metrics` (`realizer/core/raster_exporter.gd:148-156`), samples in `graph-tools/Saved_Layouts/` | A Python reader for `metrics.diagnostics` and `metrics.validation`. Limits: inflated timings, no progression `stats`, no multi-point results, and the export must be made by hand in the editor. |
| Designer interaction logs for a user study | None. `GraphHistory` keeps command names in memory only (`core/editor/graph_history.gd`). Raster actions are not logged. | Not possible without a new feature. |
