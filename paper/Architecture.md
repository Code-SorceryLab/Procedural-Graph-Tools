# Procedural Graph Tools (Charon): Code Architecture

This file describes the code architecture of Procedural Graph Tools (PGT, also called Charon). It is written for a paper figure and a system section. Every statement points to a file under `graph-tools/scripts/` unless another root is given. All paths and line numbers refer to the working tree on 2026-12-10. Nothing here was confirmed by running Godot. All behavior was read from the code.

Terms used below:

- Graph: the abstract level layout. Nodes are rooms or places. Edges are connections.
- Modifier: one step of the graph generation pipeline. It reads and writes the graph.
- Realizer (also called rasterizer): the code that turns a graph into a 2D tile grid.
- Pass: one step of the realizer, for example room allocation or wall generation.
- Recipe: the set of parameters the realizer reads. In code this is a Dictionary named `params` or `exec_params`.
- Snapshot: a copy of the grid taken after a pass, used by the timeline view.
- Validator: a flood-fill agent that walks the grid, picks up keys, opens doors, and reports reachability.
- Partial regeneration: re-running the realizer on a subset of graph nodes and edges, on top of the previous grid.
- Trigger: a grid entity. When the validator reaches it, a partial regeneration starts.
- Temporal state: the validator memory carried across a partial regeneration (inventory, trigger use counts, anchor cell).

## 1. Layered component diagram

The diagram shows modules and their main dependencies. An arrow means "calls or reads".

```mermaid
flowchart TB
    subgraph L1["Editor and UI layer"]
        GE["GraphEditor<br/>core/graph_editor.gd"]
        GR["GraphRenderer<br/>core/graph_renderer.gd"]
        TOOLS["Interactive tools<br/>graph_tools/*.gd"]
        INSP["Inspectors<br/>controllers/inspector/*.gd"]
        RUI["Realizer UI: tabs and designers<br/>realizer/ui/*.gd"]
        PEX["Pattern extractor popup<br/>ui/pattern_extractor_popup.gd"]
    end

    subgraph L2["Command pipeline"]
        CMD["GraphCommand subclasses<br/>commands/*.gd"]
        HIST["GraphHistory (undo/redo)<br/>core/editor/graph_history.gd"]
        REC["GraphRecorder<br/>utils/graph_recorder.gd"]
    end

    subgraph L3["Graph model"]
        G["Graph: nodes, edge_store, zones, agents<br/>core/graph.gd"]
        ND["NodeData<br/>core/node_data.gd"]
        SEM["SemanticRegistry<br/>core/semantic_registry.gd"]
    end

    subgraph L4["Graph generation and analysis"]
        PC["PipelineController<br/>controllers/pipeline_controller.gd"]
        MOD["GraphModifier subclasses<br/>algorithms/transformations/*.gd"]
        AG["Agents: Simulation, AgentWalker,<br/>behaviours, capabilities<br/>core/agent_simulation/"]
        AC["AnalysisController<br/>controllers/analysis_controller.gd"]
        GM["GraphMetrics and analysis_*<br/>utils/graph_metrics.gd, algorithms/analysis/"]
        EC["ExperimentController and ExperimentRunner<br/>controllers/experiment_controller.gd, utils/experiment_runner.gd"]
    end

    subgraph L5["Realizer"]
        RC["RealizerController<br/>controllers/realizer_controller.gd"]
        REM["RealizerExecutionManager (threads)<br/>realizer/core/realizer_execution_manager.gd"]
        GRZ["GraphRealizer.realize<br/>realizer/core/graph_realizer.gd"]
        PASSES["Passes: rooms, edges, smoothing, erosion, zones,<br/>distance, structures, scatter, triggers, walls, WFC<br/>realizer/core/*.gd"]
        DIST["DistributionEngine (decks)<br/>realizer/core/distribution_engine.gd"]
        GRID["GridData: cells, entities, atlas overrides<br/>realizer/core/grid_data.gd"]
        OWN["Ownership maps on GraphRealizer:<br/>cell_to_nodes, cell_to_edges, room_cells,<br/>core_path_cells, reserved_cells, critical_path_cells"]
        PROG["Progression: region mapper, pathing analyst,<br/>locker, report builder<br/>realizer/core/progression/"]
        VAL["GenerationValidator<br/>realizer/core/generation_validator.gd"]
        REG["DynamicRegenUtils<br/>realizer/core/dynamic_regen_utils.gd"]
        CFG["ConfigManager presets<br/>utils/config_manager.gd"]
    end

    subgraph L6["Output"]
        SER["GraphSerializer: JSON, GraphML, GEXF<br/>utils/graph_serializer.gd"]
        EXP["RasterExporter (raster JSON)<br/>realizer/core/raster_exporter.gd"]
        GAME["Demo game LevelImporter<br/>test-demo/graph-tools-demo-game/scripts/level_importer.gd"]
    end

    TOOLS --> CMD
    INSP --> CMD
    GE --> HIST
    CMD --> G
    HIST --> CMD
    GE --> GR
    GR --> G
    PC --> MOD
    MOD --> REC
    REC --> CMD
    PEX --> MOD
    AG --> G
    AC --> GM
    GM --> G
    EC --> MOD
    EC --> GM
    RUI --> RC
    RC --> REM
    RC --> REG
    RC --> EXP
    REM --> DIST
    REM --> GRZ
    REM --> VAL
    GRZ --> PASSES
    GRZ --> REG
    GRZ --> PROG
    GRZ --> VAL
    PASSES --> GRID
    PASSES --> OWN
    PROG --> GRID
    REG --> OWN
    REG --> GRID
    VAL --> GRID
    DIST --> CFG
    RUI --> CFG
    G --> SER
    GRZ --> G
    EXP --> GRID
    EXP --> CFG
    EXP --> GAME
```

Evidence for the main edges:

- Tools and inspectors create `GraphCommand` objects. `GraphEditor` commits them to `GraphHistory` (`core/graph_editor.gd`, `core/editor/graph_history.gd`).
- The pipeline runs each modifier on a worker thread with a `GraphRecorder`. The recorder turns every change into a command. The controller wraps them in a `CmdBatch` and commits it, so pipeline output is undoable (`controllers/pipeline_controller.gd:358-388`, `utils/graph_recorder.gd:5`).
- `RealizerController` builds the recipe and calls `RealizerExecutionManager.run_rasterization` (`controllers/realizer_controller.gd:165-174`).
- `RealizerExecutionManager` computes room and spawn "shopping lists" with `DistributionEngine`, then runs `GraphRealizer.realize` on a thread (`realizer/core/realizer_execution_manager.gd:35-67`).
- `GraphRealizer.realize` calls the passes, the progression solver, and a headless validator (`realizer/core/graph_realizer.gd:128-181`).
- `RasterExporter.export_level` reads `GridData` and `ConfigManager` definitions and writes JSON (`realizer/core/raster_exporter.gd:4-169`). The demo game reads that JSON (`test-demo/graph-tools-demo-game/scripts/level_importer.gd:41-88`).

Ownership masks do not live in `GridData`. `GridData` holds only `cells`, `entities`, and `cell_atlas_overrides` (`realizer/core/grid_data.gd:4-10`). The masks that partial regeneration needs live on the `GraphRealizer` instance (`realizer/core/graph_realizer.gd:20-31`).

## 2. Data flow of a full run

The pass order below is taken from `realizer/core/graph_realizer.gd:128-181`. It differs from the docs in two ways. `Documentation/rasterizer.md:18-34` lists walls inside the first layer and structures after progression. In the code, structures run before the progression solver, and walls run after entities and triggers. The `README.md` bullet list puts entity scattering before progression. The code runs it after progression.

```mermaid
flowchart TD
    A["Graph<br/>core/graph.gd"] --> B["Recipe: get_execution_params()<br/>realizer/ui/realizer_config_manager.gd"]
    B --> C["Add regen_triggers from Triggers tab<br/>controllers/realizer_controller.gd:172"]
    C --> D["DistributionEngine.generate_shopping_lists<br/>room decks and spawn decks<br/>realizer_execution_manager.gd:56-61"]
    D --> E["GraphRealizer.realize on a thread<br/>graph_realizer.gd:33"]
    E --> F["Register palette, size grid from graph bounds<br/>graph_realizer.gd:39-75"]
    F --> S0["Snapshot: Start"]
    S0 --> P1["1 RoomAllocator.allocate"]
    P1 --> P2["2 EdgeRouter.route"]
    P2 --> P3["3 CellularSmoother.smooth"]
    P3 --> P4["4 PathEroder.erode"]
    P4 --> P5["5 ZoneDecorator.decorate"]
    P5 --> P6["6 DistanceMapper.map"]
    P6 --> P7["7 StructurePlacer.place"]
    P7 --> P8["8 ProgressionSolver.analyze<br/>region mapper, pathing analyst,<br/>locker, report builder"]
    P8 --> P9["9 EntityScatterer.scatter"]
    P9 --> P10["10 TriggerPlacer.place"]
    P10 --> P11["11 WallGenerator.generate"]
    P11 --> P12["12 TexturalWFCPass.apply"]
    P12 --> V1["Headless GenerationValidator<br/>fast_forward, get_final_analytics<br/>graph_realizer.gd:179-181"]
    V1 --> R["progression_report meta:<br/>stats, settings, meta (seed, time_ms,<br/>slowest_steps, counters), analytics"]
    R --> V2["Multi-point validation on main thread:<br/>spawn, temporal anchor, consumed triggers<br/>realizer_execution_manager.gd:92-138"]
    V2 --> UI["Report tab, timeline tab, overlays<br/>realizer_controller.gd:377-411"]
    UI --> X["RasterExporter.export_level<br/>raster JSON with optional metrics"]
    X --> GAME["Demo game LevelImporter"]

    P1 -.->|"snapshot after each pass"| SNAP["_snapshots array<br/>realizer_controller.gd:16, 366-375"]
    P12 -.-> SNAP
```

Notes on the flow:

- Each pass is followed by `emit.call(name)`. The `emit` lambda copies the grid cells, entities, and atlas overrides. It records the step duration. It then sends a snapshot to the main thread (`realizer/core/graph_realizer.gd:112-126`). Some passes also emit internal sub-steps (for example `RoomAllocator.allocate` receives `emit`, and the progression modules emit "Solver: ..." steps in `realizer/core/progression/progression_locker.gd:204,351,464,504`).
- `emit` sleeps 150 ms after each snapshot (`OS.delay_msec(150)`, `realizer/core/graph_realizer.gd:126`). The sleep happens after the duration is read, so it is charged to the next step. Both `time_ms` and every `slowest_steps` duration include this delay.
- In a full run all five layer toggles are forced on (`realizer/core/graph_realizer.gd:133-138`).
- The validator runs twice for a full run: once headless inside the thread (`graph_realizer.gd:179`), and again as a multi-point validation after the thread returns (`realizer_execution_manager.gd:98-101`).

## 3. Partial regeneration sequence

Two entry points exist. The designer can press "Regenerate Selection" in the Generator tab, or the validator can reach a trigger cell during an interactive validation run. Both reach `_execute_partial_regeneration` in `controllers/realizer_controller.gd:234`.

```mermaid
sequenceDiagram
    autonumber
    actor D as Designer
    participant GT as GeneratorTab / TriggersTab
    participant RC as RealizerController
    participant REM as RealizerExecutionManager
    participant VT as Validator thread (GenerationValidator)
    participant RU as DynamicRegenUtils
    participant GRZ as New GraphRealizer
    participant P as Passes and ProgressionSolver

    alt Designer selection
        D->>GT: select nodes or edges, press Regenerate Selection
        GT->>RC: regenerate_selection_requested
        RC->>RC: _on_regenerate_selection_pressed (lines 320-341)
    else Trigger reached during validation
        VT->>VT: step() finds trigger cell, increments consumed_triggers[id], sets last_trigger_pos
        VT->>REM: payload.hit_trigger, state set to PAUSED
        REM->>RC: validation_trigger_hit(trigger_id)
        RC->>RC: _on_trigger_test_requested reads trigger mask and overrides (lines 666-682)
    end

    RC->>RC: _calculate_infected_topology: incident edges, spatial overlap, incident edges again (lines 202-232)
    RC->>RU: get_exact_overlapping_topology(realizer, nodes, edges)
    RU-->>RC: nodes and edges that share cells with the targets
    RC->>RU: get_dirty_rect(realizer, graph, nodes, edges)
    RU-->>RC: bounding box of old cells plus 15-cell pad around new node positions, plus 4-cell pad
    RC->>RC: exec_params gets regen_dirty_rect, regen_target_nodes, regen_target_edges, regen_triggers, trigger overrides
    opt Validator thread is running
        RC->>REM: get_temporal_snapshot()
        REM->>VT: get_temporal_snapshot()
        VT-->>RC: inventory, consumed_triggers, anchor (frontier head or last visited)
        RC->>RC: exec_params.temporal_state = snapshot
    end
    opt trigger_handling == 0 in Validation tab
        RC->>D: ConfirmationDialog "Regeneration Impending", warns if dirty rect overlaps explored cells
        D-->>RC: Regenerate or Ignore Trigger
    end
    RC->>REM: run_rasterization(graph, exec_params, biomes, old_realizer)
    REM->>RC: rasterization_started(is_partial = true), validator paused, not cancelled
    REM->>GRZ: realize(graph, params, lists, callback, old_realizer)
    GRZ->>GRZ: archive start and end positions, clone grid, entities, atlas overrides, ownership maps (lines 76-98)
    GRZ->>RU: carve_dirty_rect(realizer, params, rect, nodes, edges)
    RU->>RU: get_wipe_map: cells in rect not owned by non-target nodes or edges, plus all target-owned cells
    RU->>GRZ: wipe cells, masks, atlas overrides, entities per layer toggles
    GRZ->>P: run passes gated by regen_layer_geometry, progression, structures, entities, textures
    P->>P: RoomAllocator, EdgeRouter, StructurePlacer, EntityScatterer skip non-target nodes or edges
    P->>P: Smoother, PathEroder, ZoneDecorator, WallGenerator limit work to regen_dirty_rect
    P->>P: ProgressionSolver remaps all regions, restores archived locks and keys, reads temporal_state
    GRZ->>GRZ: headless validator, report, set_meta regen_dirty_rect
    GRZ-->>REM: grid
    REM->>REM: multi-point validation from spawn, anchor, and each consumed trigger, using temporal_state
    REM->>RC: rasterization_finished(realizer, report)
    RC->>REM: update_validation_grid(new grid, dirty_rect, re_explore)
    REM->>VT: pending grid picked up in loop
    VT->>VT: update_world(new_grid, dirty_rect, re_explore)
    Note over VT: re_explore false: keep visited cells outside the rect and still walkable, rebuild frontier, filter pending doors, triggers, stuck doors
    Note over VT: re_explore true: clear visited and queue, keep inventory and consumed_triggers, restart from last trigger cell or last surviving visited cell
    VT-->>RC: redraw payload
```

State carried across a partial regeneration:

| State | Where it is captured | Where it is used |
|---|---|---|
| Inventory (collected key types) | `GenerationValidator.get_temporal_snapshot`, `realizer/core/generation_validator.gd:318-328`. The live validator also keeps its own `inventory` across `update_world` (lines 63-155 do not clear it). | `ProgressionLocker` reads `temporal_state` (`realizer/core/progression/progression_locker.gd:27`). Multi-point validators load it with `load_temporal_state` (`realizer/core/realizer_execution_manager.gd:99,110,131`). |
| Trigger use counts (`consumed_triggers`, id to count) | `generation_validator.gd:198,277,326` | Locker decides whether to withhold a key behind a trigger or drop the temporal key (`progression_locker.gd:129,407`). Validator skips triggers whose count reached `max_uses` (`generation_validator.gd:189,262`). |
| Anchor cell | Head of the validator frontier, or last visited cell (`generation_validator.gd:319-322`) | Locker computes the "player wake" path from start to the anchor region and refuses to lock portals on it (`progression_locker.gd:28-48,263-276`). Multi-point validation starts a run at the anchor (`realizer_execution_manager.gd:107-115`). |
| Start and end positions | Archived from the old grid into `_archived_start_pos`, `_archived_end_pos` (`graph_realizer.gd:79-82`) | If the wipe removed the markers, the pathing analyst recovers them (`progression/progression_pathing_analyst.gd:83-85`). |
| Grid, entities, atlas overrides, ownership maps, custom room cells | Cloned from the old realizer (`graph_realizer.gd:84-98`) | Passes skip or protect cells outside the targets. |
| Last trigger cell | `last_trigger_pos` on the live validator (`generation_validator.gd:205,280`) | `update_world` with `re_explore` uses it as the restart pin (`generation_validator.gd:87-99`). It is not part of the temporal snapshot dictionary. |

## 4. Key data structures

| Structure | File | Content |
|---|---|---|
| `Graph` (Resource) | `core/graph.gd:1-36` | `nodes`: Dictionary from node id (String) to `NodeData`. `edge_store`: Dictionary from directed key `"u->v"` to `{u, v, weight, direction, custom}` (`core/graph.gd:146-182`). An undirected edge is stored as two directed records. `zones`: Array of `GraphZone`. `agents`: Array of `AgentWalker`. `_adjacency_map`: cache for pathfinding. `_spatial_grid`: spatial index. The comment at lines 10-12 still describes an older key format (`nodeA___nodeB`, direction 0/1/2). The code uses `"u->v"` with direction always 1. |
| `NodeData` (Resource) | `core/node_data.gd` | Fields: `position`, `type`, `shape`, `custom_data`. `type` is the semantic category, for example a biome key. `shape` is a RoomShape enum. `custom_data` is a free Dictionary. Custom rooms store `_is_custom_room`, `_custom_room_ref`, `_custom_doorways`, and `_grid_center` in it (see `graph-tools/Saved_Graphs/zelda_dungeon.json`). |
| Realizer edge id | `controllers/realizer_controller.gd:214,338`, `realizer/core/edge_router.gd:81` | The realizer names an edge by its sorted endpoint ids joined with `_`. This differs from the `"u->v"` key of `Graph.edge_store`. |
| `GridData` | `realizer/core/grid_data.gd` | Fields: `width`, `height`, `cells`, `palette`, `entities`, `cell_atlas_overrides`. `cells` is a PackedInt32Array of palette ids in row-major order (index `y * width + x`). `palette` is a `TilePalette`. `entities` maps a Vector2i to an entity Dictionary. Each entity has a `type`: `start_point`, `end_point`, `key`, `door`, `trigger`, `structure`, `scatter_set`, or `fringe`. `cell_atlas_overrides` maps a Vector2i to an atlas coordinate. Custom rooms and the textural WFC pass write it. |
| Ownership and protection maps | `realizer/core/graph_realizer.gd:20-31` | `cell_to_nodes` maps a cell to the set of node ids that own it. `cell_to_edges` maps a cell to the set of realizer edge ids. Protection sets: `room_cells`, `core_path_cells`, `critical_path_cells`, `reserved_cells`. `distance_field` maps a cell to its distance from the nearest non-walkable cell (`realizer/core/distance_mapper.gd`). `floor_to_semantic` maps a floor tile id to a biome key. More data is stored with `set_meta`: `custom_room_cells`, `progression_report`, `progression_map_data`, `cell_to_region`, `cell_to_area`, `leaf_regions`, `vault_regions`, `regen_dirty_rect`, and `metric_*` counters (`graph_realizer.gd:195-204`, `progression/progression_report_builder.gd:155-181`). |
| Snapshot | `realizer/core/realizer_execution_manager.gd:70-80` | `{name, cells, entities, atlas_overrides, w, h, duration}`. Stored in `RealizerController._snapshots` (`controllers/realizer_controller.gd:16`). Snapshots are kept only in memory. |
| Temporal state snapshot | `realizer/core/generation_validator.gd:318-328` | `{inventory: Array of key types, consumed_triggers: Dictionary id to count, anchor: Vector2i}`. Passed in the recipe as `temporal_state`. |
| Trigger definition | `controllers/realizer_controller.gd:620-629`, saved by `ConfigManager.save_regen_triggers` (`utils/config_manager.gd:666`) | `{name, placement_mode (1 local, 2 progression), target_nodes, target_edges, global_overrides, biome_overrides}`, plus optional `global_spawn_decks`, `global_room_decks`. `global_overrides` can hold `max_uses`, `realizer_seed`, placement filters, and the `regen_layer_*` toggles (`realizer/ui/biome_designer_popup.gd:301-330`). |
| Progression report | `realizer/core/progression/progression_report_builder.gd:162-181`, extended in `graph_realizer.gd:183-206` and `realizer_execution_manager.gd:138` | Path keys: `start_region`, `end_region`, `spine_path`, `regions`, `region_adj`. Lock keys: `locks`, `keys`, `critical_locks`, `vault_locks`. Summary keys: `stats`, `settings`, `meta`, `analytics`, `multi_point_analytics`. Each region has id, depth, area, on_spine, and biome_keys. `stats` holds region counts and the lists of leaves, corridors, hubs, multi-way doors, and empty regions. It also holds `avg_backtrack`, `lock_count`, `key_count`, `max_depth`, `area_count`, and `spine_length`. It names the start and end placement method. `meta` holds the seed, `time_ms`, `slowest_steps`, and four counters: placed and rejected custom rooms, sealed doorways, failed routes, and WFC contradictions. `analytics` is the validator output. |
| Validator analytics | `realizer/core/generation_validator.gd:378-405` | `is_playable`, `total_walkable`, `reachable_walkable`, `coverage_percent`, `keys_collected`, `keys_missed`, `permanently_locked`, `unreachable_entities`. |
| Graph file (JSON) | `utils/graph_serializer.gd:6-59` | `meta` (version 1.6, timestamp, next_ticket), `legend` (semantic categories), `schema` (semantic properties), `nodes`, `edges` (u, v, w, dir, data), `agents`, `zones`. It does not store the pipeline recipe or the realizer recipe. |
| Raster JSON (export) | `realizer/core/raster_exporter.gd:10-156` | `meta` (exporter_version "1.0", grid_width, grid_height, timestamp). `definitions`: `tile_mapping` (palette id to visual mapping), `structures`, `entities` (scatter sets), `biomes`, all loaded from `ConfigManager`. `layers`: `Terrain` (IntGrid of palette ids), optional `Tile_Overrides` (AtlasGrid, `[-1,-1]` for none), `Instances` (InstanceList: every grid entity plus `x`, `y`), `Collision_Mask` (IntGrid, 1 for non-walkable tiles and solid structure footprints). Optional `metrics`: `diagnostics` (report `meta`) and `validation` (report `analytics`). The export does not include the graph, the recipe, trigger definitions, the progression `stats` block, or `multi_point_analytics`. A sample is `graph-tools/Saved_Layouts/dungeon_raster_1795110898.494.json`. |

## 5. Extension points

Each extension point below names the interface file and the place where the new class must be registered. No plugin system exists. Every extension needs a code edit in a central list or function.

### 5.1 Add a pipeline modifier

Interface: `algorithms/transformations/graph_modifier.gd` (class `GraphModifier`, a Resource).

1. Create a script that extends `GraphModifier`. In `_init()`, call `super._init()` and set `modifier_name` and `category`. The category is one of GENERATOR, TOPOLOGY, GEOMETRY, SEMANTIC (`graph_modifier.gd:4-9`).
2. Override `get_settings()`. Return `super.get_settings()` plus your schema entries. The base entry is `modifier_seed` (`graph_modifier.gd:25-34`). `utils/settings_ui_builder.gd` draws the panel from this schema.
3. Override `execute(recorder: GraphRecorder)`. Call `setup_rng()` first. Read parameters from `local_settings`. Change the graph only through the recorder, so that the change becomes undoable commands (`utils/graph_recorder.gd`).
4. Optional: override `get_required_semantics()` to register categories and properties before the worker thread starts (`graph_modifier.gd:94-121`). Use `get_context_nodes()` and `get_context_edges()` to act only on nodes and edges that the previous step touched (`graph_modifier.gd:60-80`).
5. Add the script to `GraphSettings.available_modifiers` (`core/graph_settings.gd:20-45`). The pipeline dropdown (`controllers/pipeline_controller.gd:124-132`), the recipe loader (`utils/graph_serializer.gd:658`), and the experiment tab read this list.

A GENERATOR modifier wipes the graph before it runs (`controllers/pipeline_controller.gd:345-356`). Recipes match modifiers by display name on load, so `modifier_name` must stay stable.

### 5.2 Add a rasterizer pass

Interface: none. There is no pass base class and no pass registry. Each pass is a `RefCounted` class with one static entry function, for example `static func smooth(realizer: GraphRealizer, default_floor_id: int, params: Dictionary)` (`realizer/core/cellular_smoother.gd:4`).

1. Create a class with a static entry function. Pass it the `GraphRealizer`, which holds `grid` and the ownership maps. Pass it the recipe `params`. A pass that needs topology also gets the `Graph`.
2. Call it from `GraphRealizer.realize` at its place in the order (`realizer/core/graph_realizer.gd:140-176`). Put the call inside the block of its layer toggle. Follow it with `emit.call("Step name")`. The emit call adds a timeline snapshot and a timing entry.
3. Read new parameters from `params`. Global parameters come from the Generator tab schema (`realizer/ui/rasterizer_views/generator_tab_view.gd`) through `RealizerConfigManager.get_execution_params` (`realizer/ui/realizer_config_manager.gd:133-141`). Per-biome overrides are filtered by key name in `_build_filtered_biomes` (same file, lines 143 onward), so a new biome key must be added there.
4. For partial regeneration, the pass must respect `regen_target_nodes`, `regen_target_edges`, or `regen_dirty_rect`, as the existing passes do (for example `realizer/core/room_allocator.gd:16-17,99`, `realizer/core/path_eroder.gd:15-20`). If the pass creates floor cells, it must write `cell_to_nodes` or `cell_to_edges`. Otherwise later partial regenerations cannot find or protect those cells (`realizer/core/dynamic_regen_utils.gd:91-135`).
5. If the pass creates a new entity type, add a deletion rule for it in `DynamicRegenUtils.carve_dirty_rect` (`dynamic_regen_utils.gd:170-182`). If the entity affects reachability, add it to `GenerationValidator._parse_entities_and_floors` (`realizer/core/generation_validator.gd:345-375`). If the demo game must show it, add a case in `test-demo/graph-tools-demo-game/scripts/level_importer.gd:161-302`.
6. Use a local `RandomNumberGenerator` seeded from `params["realizer_seed"]` plus a pass-specific suffix, as the existing passes do (for example `realizer/core/trigger_placer.gd:9-11`). Use `SeedUtils.pick_random` and `SeedUtils.shuffle` (`utils/seed_utils.gd`) instead of the global `Array.shuffle()` or `pick_random()`.

### 5.3 Add an agent behaviour or capability

Interfaces: `core/agent_simulation/Behaviours/agent_behaviour.gd` (class `AgentBehavior`) and `core/agent_simulation/agent_capability.gd` (class `AgentCapability`).

1. Behaviour: extend `AgentBehavior` and override `step(agent, graph, context)`. Optional overrides: `enter`, `exit`, `get_debug_overlay_data`.
2. Register the behaviour in `core/agent_simulation/agent_walker.gd`. Add an enum value and a label in `OPTIONS_BEHAVIOR`, and a case in `_refresh_brain` (`agent_walker.gd:301-310`).
3. Use the agent RNG, not the global RNG, so that a reset replays the same run (`agent_walker.gd:113-135`).
4. Capability: extend `AgentCapability` and override `setup(graph)` and `tick(delta)`. Add it in `AgentWalker._init` (`agent_walker.gd:121-124`). There is no capability registry.
5. Agents act on the graph only, not on the raster grid. The simulation writes through a `GraphRecorder` and commits one `CmdBatch` per step (`core/agent_simulation/simulation.gd:16-74`).

### 5.4 Add a graph metric

Interface: none. Metrics are dispatched by hand in two places.

1. Add a `_calculate_<name>` call in `GraphMetrics.generate_report` (`utils/graph_metrics.gd:53-106`), optionally behind a new option in the options schema (`graph_metrics.gd:8-46`). A slow metric follows the pattern of the `algorithms/analysis/analysis_*.gd` classes: `calculate`, `calculate_async`, and a `calculation_finished` signal.
2. Add a display block and a tooltip in `controllers/analysis_controller.gd` (`_populate_results_ui`, lines 194-227, tooltips near line 60).
3. Add the metric again in `ExperimentRunner._extract_core_metrics` (`utils/experiment_runner.gd:131-250`). The runner does not call `generate_report`, so a metric added only to `GraphMetrics` does not appear in experiment CSV files.

Raster-level metrics are a separate path. The validator returns them from `GenerationValidator.get_final_analytics` (`realizer/core/generation_validator.gd:378-405`). The progression report builder computes topology statistics of the raster (`realizer/core/progression/progression_report_builder.gd:79-139`). `GraphRealizer.realize` adds pass counters through `set_meta("metric_...")` (`realizer/core/graph_realizer.gd:191-200`). A new raster metric goes into one of these three places. To reach the exported JSON, it must be inside the report `meta` or `analytics` block (`realizer/core/raster_exporter.gd:148-156`).

## 6. Size table

Command used (run from `graph-tools/scripts/`), one group per line:

```sh
c(){ printf "%s\t" "$1"; shift; cat "$@" | wc -l; }
c "Graph model" core/graph.gd core/node_data.gd core/graph_zone.gd core/semantic_registry.gd core/graph_settings.gd
c "Editor+render" core/graph_editor.gd core/graph_renderer.gd core/editor/*.gd core/game_player.gd autoloads/*.gd utils/graph_camera.gd utils/graph_input_handler.gd utils/graph_clipboard.gd utils/graph_icon_library.gd utils/grid_renderer.gd utils/spatial_grid.gd utils/priority_queue.gd
c "Commands" commands/*.gd
c "Tools" graph_tools/*.gd graph_tools/components/*.gd
c "Modifiers" algorithms/transformations/*.gd core/physics_simulation/*.gd utils/seed_utils.gd
c "Pattern" utils/graph_pattern_extractor.gd ui/pattern_extractor_popup.gd ui/pattern_card.gd
c "Agents" core/agent_simulation/*.gd core/agent_simulation/*/*.gd
c "Analysis" algorithms/analysis/*.gd algorithms/pathfinding/*.gd utils/graph_metrics.gd utils/graph_validator.gd
c "Experiments" utils/experiment_runner.gd utils/experiment_builder.gd utils/graph_recorder.gd
c "Realizer passes" realizer/core/room_allocator.gd realizer/core/edge_router.gd realizer/core/cellular_smoother.gd realizer/core/path_eroder.gd realizer/core/zone_decorator.gd realizer/core/distance_mapper.gd realizer/core/structure_placer.gd realizer/core/entity_scatterer.gd realizer/core/distribution_engine.gd realizer/core/trigger_placer.gd realizer/core/wall_generator.gd realizer/core/textural_wfc_pass.gd realizer/core/wfc_solver.gd realizer/core/wfc_pattern_extractor.gd
c "Realizer orchestration+data" realizer/core/graph_realizer.gd realizer/core/realizer_execution_manager.gd realizer/core/grid_data.gd realizer/core/tile_palette.gd realizer/core/tilemap_adapter.gd
c "Progression" realizer/core/progression/*.gd
c "Validator" realizer/core/generation_validator.gd realizer/core/validator_visualizer.gd
c "Regen" realizer/core/dynamic_regen_utils.gd
c "Export" realizer/core/raster_exporter.gd utils/map_exporter.gd utils/graph_serializer.gd
c "Realizer UI" realizer/ui/*.gd realizer/ui/*/*.gd
c "Controllers" controllers/*.gd controllers/inspector/*.gd
c "Other UI" ui/algorithm_settings_popup.gd ui/grid_canvas_painter.gd ui/semantic_data_editor.gd ui/settings_window.gd ui/sidebar.gd ui/toolbar.gd ui/tool_button.gd utils/settings_ui_builder.gd utils/documentation_tools.gd
c "Config" utils/config_manager.gd
```

The total was computed with `find graph-tools -name "*.gd" | xargs cat | wc -l` (36,664 lines). The rows below sum to that total. The demo game was counted separately with `cat test-demo/graph-tools-demo-game/scripts/*.gd | wc -l`. Line counts include comments and blank lines.

| Subsystem | Files | Lines |
|---|---|---|
| Graph model | `core/graph.gd`, `node_data.gd`, `graph_zone.gd`, `semantic_registry.gd`, `graph_settings.gd` | 1,249 |
| Editor and rendering | `core/graph_editor.gd`, `graph_renderer.gd`, `core/editor/*`, `core/game_player.gd`, `autoloads/*`, `utils/graph_camera.gd`, `graph_input_handler.gd`, `graph_clipboard.gd`, `graph_icon_library.gd`, `grid_renderer.gd`, `spatial_grid.gd`, `priority_queue.gd` | 3,419 |
| Command pipeline | `commands/*` | 502 |
| Interactive tools | `graph_tools/*` | 2,371 |
| Pipeline modifiers | `algorithms/transformations/*`, `core/physics_simulation/*`, `utils/seed_utils.gd` | 3,527 |
| Pattern extraction UI and extractor | `utils/graph_pattern_extractor.gd`, `ui/pattern_extractor_popup.gd`, `ui/pattern_card.gd` (the grow modifier is counted under modifiers) | 565 |
| Agents | `core/agent_simulation/**` | 1,697 |
| Analysis and pathfinding | `algorithms/analysis/*`, `algorithms/pathfinding/*`, `utils/graph_metrics.gd`, `utils/graph_validator.gd` | 2,451 |
| Experiments and recording | `utils/experiment_runner.gd`, `experiment_builder.gd`, `graph_recorder.gd` | 639 |
| Realizer passes | `realizer/core/` room_allocator, edge_router, cellular_smoother, path_eroder, zone_decorator, distance_mapper, structure_placer, entity_scatterer, distribution_engine, trigger_placer, wall_generator, textural_wfc_pass, wfc_solver, wfc_pattern_extractor | 2,768 |
| Realizer orchestration and grid data | `realizer/core/graph_realizer.gd`, `realizer_execution_manager.gd`, `grid_data.gd`, `tile_palette.gd`, `tilemap_adapter.gd` | 719 |
| Progression | `realizer/core/progression/*` | 1,426 |
| Validator | `realizer/core/generation_validator.gd`, `validator_visualizer.gd` | 486 |
| Partial regeneration utilities | `realizer/core/dynamic_regen_utils.gd` | 182 |
| Export and serialization | `realizer/core/raster_exporter.gd`, `utils/map_exporter.gd`, `utils/graph_serializer.gd` | 961 |
| Realizer UI (tabs and designers) | `realizer/ui/**` | 6,460 |
| Controllers (incl. inspectors) | `controllers/**` | 4,854 |
| Other UI | `ui/algorithm_settings_popup.gd`, `grid_canvas_painter.gd`, `semantic_data_editor.gd`, `settings_window.gd`, `sidebar.gd`, `toolbar.gd`, `tool_button.gd`, `utils/settings_ui_builder.gd`, `utils/documentation_tools.gd` | 1,653 |
| Preset storage | `utils/config_manager.gd` | 735 |
| Total, editor (`graph-tools/`) | | 36,664 |
| Demo game (`test-demo/graph-tools-demo-game/scripts/`) | 9 files | 498 |

Partial regeneration itself is small in code. The core logic has five parts:

- `dynamic_regen_utils.gd` (182 lines).
- `RealizerController._calculate_infected_topology` and `_execute_partial_regeneration` (about 140 lines, `controllers/realizer_controller.gd:202-342`).
- The clone branch of `GraphRealizer.realize` (`graph_realizer.gd:76-105`).
- Regeneration guards in eight passes: room allocator, edge router, cellular smoother, path eroder, zone decorator, structure placer, entity scatterer, wall generator.
- `GenerationValidator.update_world` (`generation_validator.gd:63-155`).
