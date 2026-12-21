# Windrush performance review — 21 December 2026

## Summary

The current CPU simulation has significant uneven frame costs near breaking waves and with fleets of NPCs. The core windsurfing physics and character animation are comparatively inexpensive. At 60 Hz the entire frame has a 16.67 ms budget. Coastal lip rebuilds alone can exceed that budget.

### CPU measurements (Apple M3, Godot 4.8)

An isolated copy of the current working tree was instrumented with timings around the actual game physics update. Each scenario used 90 warm-up ticks followed by 300 measured ticks at a simulated 60 Hz, with automatic trim and a moving player. The reef used 2.4 m swell and a 40 m wavelength. The other locations used their default sea conditions. NPC counts are the number spawned. These are headless CPU times per physics tick in milliseconds, excluding rendered frame time.

| Scenario | NPCs | Median | 95th percentile |
|---|---:|---:|---:|
| Island, open water | 4 | 3.14 | 11.92 |
| Island, reef | 4 | 3.68 | 23.61 |
| Broadwater, launch area | 4 | 5.78 | 15.27 |
| Shearwater, solo | 0 | 4.54 | 26.92 |
| Shearwater, default | 4 | 5.15 | 26.34 |
| Shearwater, maximum fleet | 12 | 6.32 | 35.53 |

These are short scenarios. Occasional large external timing outliers affected the mean for Broadwater, so the median and 95th percentile are the more useful comparison.

### Native graphical measurements

The graphical pass completed using OpenGL 4.1 Metal Compatibility on the Apple M3, with vsync disabled and a fixed 1920 × 1080 3D viewport (except the explicit 720p run). The table uses reciprocal mean rendered-frame interval for average FPS, and the 95th-percentile frame interval to describe stutter. The benchmark advanced the same simulation for five measured simulated seconds per scenario.

| Scenario | NPCs | Resolution | Average FPS | Frame p95 (ms) | Mean visible draw calls | Mean visible primitives | Physics p95 (ms) |
|---|---:|---|---:|---:|---:|---:|---:|
| Island, open water | 4 | 1080p | 97.2 | 19.2 | 489 | 352,797 | 12.1 |
| Island, reef | 4 | 1080p | 48.4 | 37.7 | 594 | 371,880 | 23.9 |
| Broadwater | 4 | 1080p | 76.1 | 21.8 | 938 | 557,167 | 15.2 |
| Shearwater, solo | 0 | 1080p | 51.9 | 35.0 | 458 | 1,211,330 | 25.7 |
| Shearwater, default | 4 | 1080p | 28.4 | 63.8 | 829 | 1,220,451 | 26.4 |
| Shearwater, maximum fleet | 12 | 1080p | 9.1 | 140.8 | 1,409 | 1,264,112 | 34.2 |
| Shearwater, default | 4 | 720p | 38.6 | 50.9 | 823 | 1,218,987 | 26.4 |

The drop from solo to four NPCs at Shearwater coincides with a large increase in draw calls and a small increase in visible primitives. The drop to 720p improves average FPS by 36%, while the physics timing is practically identical. This indicates both simulation and rendering constraints. These short sequential benchmark runs are snapshots and do not establish sustained thermal performance or exact GPU execution time.

## Findings and priorities

1. **Breaking-wave mesh rebuilds.** `scripts/coastal_lips.gd` updates crest columns and reconstructs the lip mesh together roughly 15 times per second at 60 Hz. On the reef, a diagnostic run measured 7.43 ms mean for column updates and 10.92 ms for mesh construction per rebuild. The incremental crest scan averaged 1.35 ms per active scan tick. At Shearwater the corresponding mesh and column means were approximately 11.64 and 8.81 ms. Preserve the existing surf geometry and physics while distributing profile/mesh work over several ticks or using an appropriate worker for pure array calculations, with coherent publication of the completed geometry and barrel field.
2. **Repeated wake height calculations.** `scripts/wake.gd` calls the full water-height function repeatedly for identical triangle vertices. An isolated A/B experiment cached the height by position for each wake rebuild, using the same geometry and sample time. In open water the mean player wake cost fell from 1.96 to 0.81 ms and NPC update cost from 1.59 to 0.91 ms. Total physics tick mean fell from 4.02 to 2.21 ms. This is a low-risk first optimization.
3. **Synchronized NPC work.** In `scripts/npc_sailor.gd`, every sailor initializes its wake timer together and updates at the same 0.10-second interval. All twelve sailors can therefore rebuild wakes on one tick. At Shearwater, the NPC group alone reached 29.59 ms at the 95th percentile with twelve sailors. Spread wake and periodic navigation updates across ticks. In a temporary test combining the wake cache with staggered wake timers, the 95th-percentile NPC cost with twelve sailors fell to 4.26 ms, versus 29.59 ms originally. Overall Shearwater physics p95 fell to 27.39 ms, with the remaining spikes dominated by coastal geometry. Keep the simulation and collision checks responsive.
4. **Rendering workload at Shearwater and with NPCs.** In `scripts/bay_landscape.gd`, nine ocean meshes contain roughly 442,000 triangles in total before frustum culling or horizon meshes. The central tile alone has about 218,000 triangles. `shaders/ocean.gdshader` evaluates ten wave components in the fragment shader, together with wind ripples, foam and reflections. The native 1080p run submitted approximately 1.22 million visible primitives per frame at Shearwater with four sailors, compared with 353,000 in open water. Distant terrain, roads and vegetation are candidates for render-only mesh level of detail and tighter visibility bounds. The bathymetry and collision grid can retain full resolution. NPC draw calls can be reduced with simplified distant rider/rig meshes, shared materials and distance-dependent shadow casting. The 720p comparison also supports profiling the ocean fragment shader and considering an optional render-scale setting. Test these changes independently to identify actual rendering cost.

The sailing calculations averaged approximately 0.06–0.08 ms per tick, and the player animation averaged around 0.08–0.12 ms. The larger sailing area already reuses nine ocean meshes which follow the player, so its radius does not directly increase the ocean mesh allocation.

## Verification

The benchmark and A/B changes were confined to temporary copies of the game. No production game code or saved gameplay preferences were changed. The user launched the isolated graphical benchmark successfully. Rendered FPS, visible draw calls and visible primitives were captured. Direct per-pass GPU timings and longer thermal runs remain unmeasured.

## Optimization pass

Implemented after the review:

- Player wake lifetime reduced from 2.7 s to 1.25 s, with lighter foam and reuse of water heights within each mesh update. NPC wakes and spray are limited to the immediate vicinity of the player.
- Nearby NPCs retain the detailed existing rider and rig. Distant NPCs use a lightweight sail, board and rider silhouette, following the same sailing state and animation transforms. NPC wake and navigation schedules are staggered.
- The dense ocean tile is now 320 m wide, with virtually the same vertex spacing near the player; the full nine-tile footprint is retained. Coastal lip tracing concentrates on a smaller surrounding area and the detailed lip subdivision is closer to the rider.
- Inland terrain uses simplified render indices, keeping the full original shoreline grid and collision data. Shearwater woodland uses fewer, wider trees with lower-complexity meshes. Street tessellation is reduced while the street and building placement, rigging park and towers remain.
- A Graphics tab provides persistent 50–100% 3D render resolution, defaulting to 100%.

### Headless CPU comparison

Same six short scenarios and fixed 60 Hz physics ticks as the initial CPU review.

| Scenario | Before mean (ms) | After mean (ms) | Before p95 (ms) | After p95 (ms) |
|---|---:|---:|---:|---:|
| Island, open water | 4.02 | 1.35 | 11.92 | 1.72 |
| Island, reef | 8.84 | 4.53 | 23.61 | 14.40 |
| Broadwater | 8.35 | 2.16 | 15.27 | 3.16 |
| Shearwater, solo | 8.69 | 4.01 | 26.92 | 13.17 |
| Shearwater, default | 9.86 | 4.53 | 26.34 | 13.60 |
| Shearwater, maximum fleet | 13.66 | 5.55 | 35.53 | 14.75 |

The player wake in open water now averages 0.36 ms, down from 1.96 ms. At Shearwater with twelve sailors, NPC processing p95 is 1.78 ms, down from 29.59 ms. A native graphical re-run is prepared to measure rendered FPS following these changes.
