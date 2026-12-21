# Windrush Game Design

## Vision

Windrush is a colourful, fast-paced arcade windsurfing game where mastering the wind feels as rewarding as mastering a racing car. The visual direction is a charming toy-like rider and equipment on realistic-looking water, with arcade inputs and progressively more realistic sailing physics.

## Agreed direction

| Aspect | Decision |
| --- | --- |
| Title | Windrush |
| Engine | Standard Godot 4, using GDScript |
| Rendering | Compatibility renderer |
| Resolution | 1920 × 1080 by default, with scaled HUD |
| Visual style | Stylised, low-poly 3D with a Nintendo 64-era arcade aesthetic |
| Environment | Colourful coastlines, turquoise seas, animated waves, foam and wakes |
| Camera | Elevated third-person chase camera |
| Input | Keyboard and gamepad |
| Sailing controls | Hybrid arcade controls |
| Physics | Accessible arcade sailing with progressively refined wind and board physics |

## Visual direction

- **Art style.** Low-poly models, bold colours, clean silhouettes, slightly exaggerated proportions, soft modern lighting and smooth animations.
- **Rider.** A cheerful, stylised windsurfer with a slightly oversized round head, expressive face, yellow surf cap, bright turquoise rashguard and coral board shorts, with believable weight shifts, footwork and sail handling. The rider looks toward the bow while sailing, with limited neck rotation during manoeuvres.
- **Equipment.** Modern freestyle-wave equipment with a compact rounded hull, tapered rails, thruster fins, EVA pads and footstraps. A six-batten no-cam freeride sail has a broad transparent window, reinforced laminate panels, a fuller foot and selectable colour schemes. Equipment customisation is a potential progression feature.
- **Water.** Turquoise shallows transition into deeper blues, with a pronounced travelling swell, shimmering sunlight and broken whitecaps. Swell and whitecap crests run across the true wind direction and travel downwind. Water motion should be convincing within the stylised art direction.
- **Camera.** An elevated, slightly offset chase camera showcases the rider and sail, settles closer at low speed, follows turns smoothly, pulls back to the established high-speed framing by 14 m/s (about 27 knots), and keeps the horizon stable.
- **HUD.** Minimal and readable, showing speed in knots, wind direction and strength, sail trim and race information when applicable.

## Hybrid sailing controls

The player steers the board and controls how much they sheet the sail in or out. The game should be easy to pick up while giving experienced players enough control to improve their sailing technique.

- **Relative steering.** Left and right inputs turn the board relative to its current heading, with momentum and speed-dependent carving.
- **Analogue sail trim.** Squeezing the right trigger sheets in progressively and releasing it sheets out. Keyboard controls provide equivalent progressive trim. Both insufficient trim and oversheeting reduce sail power. Oversheeting stalls the sail and can deliberately depower it during a manoeuvre or while surfing.
- **Automatic sail trim.** An optional mode tracks the current apparent-wind trim optimum while the player steers. Toggle it on or off with A or DualShock Cross (X). The HUD indicates when auto trim is active.
- **Assisted tacking and gybing.** The player initiates manoeuvres by steering through the wind. The game handles the sail and rider changing sides, with timing and momentum influencing the outcome. In a conventional tack, the rider steps around the front of the mast, changes the direction their body faces, and swaps the anatomical leading foot and hand. During a basic gybe the rider stays aft of the mast and the rig rotates around the bow, with a foot change and release/regrip of the boom. Freestyle and specialised planing variants can be explored later.
- **Wipeouts.** Shore collisions and crossing the sailing area limit can cause the rider to fall. Recovery should be quick and entertaining. The wipeout message identifies the cause. Players can commit to sustained aggressive carving at high speed. Excess sail trim causes sail stall and loss of speed.

The keyboard mapping is configurable from the in-game Control Options menu. Assistance behaviour and physics parameters will be refined through playtesting. The PS4 DualShock 4 is a target gamepad for development and playtesting.

## Wind and sailing mechanics

Wind is part of the gameplay. Gusts can give the player bursts of speed, and changes in wind direction can affect a racing strategy. Reading the water should become a useful skill as the player gains experience.

Communicate wind conditions through visible ripples and gusts on the water, sail movement and a compact wind direction indicator on the HUD.

Develop the physics progressively, including sail angle, apparent wind, planing, momentum, tacking and gybing. Board banking, animated sails, water spray and wakes should communicate the board's movement and response to the wind.

### Sailing feel

- **Wind-relative performance.** Speed depends on board heading relative to wind direction and sail trim. Sailing directly into the wind removes propulsion. Reaching with good trim rewards the player with speed.
- **Apparent wind and trim.** Calculate the apparent wind from the true wind and the board's velocity. As the board accelerates across the wind, the apparent wind becomes stronger and moves towards the bow, requiring progressively tighter sail trim. Sail drive is derived from apparent wind strength, its forward force component and trim quality. Reduced board resistance when planing allows the windsurfer to exceed the true wind speed. A direct run loses apparent wind as the board approaches wind speed.
- **Planing.** Displacement builds a resistance hump as the board pushes its bow wave. Once board speed creates sufficient dynamic lift, the hump is released and resistance drops abruptly. The board lifts, accelerates, produces a cleaner high-speed wake and stronger spray and water noise, with `LIFT-OFF!` feedback. Hysteresis allows the board to remain planing somewhat below its entry speed.
- **Waves and surfing.** The board gains speed as it descends the moving swell face and slows as it climbs. When the board approaches the swell's travel speed in the downwind direction, hydrodynamic support reduces resistance, allowing it to surf a swell with a depowered rig and reach planing speed sooner. Larger waves and jumping opportunities can be developed later.
- **Speed feedback.** Convey acceleration and speed through an increasing camera field of view, spray, wakes, wind and board sounds, and controller vibration.

## Proposed game modes

- **Free Ride** — explore the coastline.
- **Slalom** — race around marked buoys.
- **Course Racing** — navigate upwind and downwind legs in a competitive race.
- **Freestyle** — perform jumps, tricks and combinations.

## First playable prototype

Start with a single windsurfer, a stretch of water and a constant wind direction. Focus on making steering, sail trim and carving across the water feel satisfying. Refine the physics and introduce changing wind conditions as the core gameplay develops.

### Development bay

The first location is a sheltered tropical bay with sandy beaches, clear turquoise water and several buoys. It is our permanent development playground for free sailing, tuning and testing. It could eventually become the tutorial location.

### Prototype 0.1 — playable free ride

The prototype uses a true wind of 9 m/s (about 17.5 knots), with a selectable direction and a beam-reach launch heading. The sail drive, trim and board resistance coefficients, 35-degree true-wind no-go zone, lift-off model and recovery timing are provisional tuning values. The bay is provisionally named Tradewind Bay.

| Action | Keyboard | DualShock 4 |
| --- | --- | --- |
| Relative steering | Left/right arrows | Left stick |
| Sheet in | Hold S or down arrow | Squeeze R2 progressively |
| Sheet out | Hold W or up arrow | Release R2 progressively |
| Toggle auto trim | A | Cross (X) |
| Reset to starting position | R | Triangle |
| Pause/control options | Esc | Options |

Keyboard trim stays at its current value when the keys are released. The green target band on the trim meter indicates the changing optimum for the apparent wind; the gold marker indicates the actual trim. The wind HUD displays separate true (turquoise) and apparent (gold) wind direction, strength and angle relative to the board.

The apparent wind model replaces the original true-wind-only target speed curve. The physical vector is the source-pointing true wind vector plus the board velocity. The simplified aerodynamic drive and resistance model is tuned for arcade play, with provisional drag relief on an efficient broad reach. The true wind still determines the no-go zone, tack/gybe classification and environmental cue direction. Wind audio follows apparent airflow while wake and board sound respond to board speed.

At the current fixed wind strength, automated tuning runs produce approximately 26.1 knots on a well-trimmed beam reach and 27.3 knots on a 110-degree broad reach. Following the rider's playtest feedback, full trim is optimal at apparent wind angles of 35 degrees or less, with the optimum easing towards 56 percent at 90 degrees and 18 percent at 180 degrees. Holding the initial 56 percent trim now keeps the board near displacement speed (about 8.1 knots) in the flat-water test. The tested 108-degree true-wind reach at 35 degrees apparent wind retains full sail power at 100 percent trim. Oversheeting remains possible when the apparent wind comes from further aft.

### Board width and the planing transition

Research places the wide-board transition around the late 1990s and early 2000s. The 1999 Starboard Go was about 85 cm wide. Formula designs grew from about 70 cm to the 100 cm class limit by 2002, and short, wide freeride boards became established in the same period. Tail width, rocker, wetted area, rider and rig mass, fin, and technique all influence early planing. [1999 equipment preview](https://www.americanwindsurfer.com/articles/1999-equipment-preview-with-ken-winner/) and [Patrik's Formula development history](https://www.windsurfing44.com/matos/Patrik_Diethelm/2012/Patrik_Diethelm_2012_Formula_V2_en.pdf#page=4).

The prototype estimates lift-off from `lift = 0.5 × water density × board speed² × board width² × lift coefficient`, solving for speed when lift reaches the combined board, rider and rig weight. The default 88 cm board, assumed 90 kg combined mass, 1025 kg/m³ seawater density and provisional lift coefficient of 0.10 give about 9.2 knots of board speed. The lift coefficient represents a simplified board shape and trim. [Jim Drake's windsurfing physics explanation](https://joewindsurfer.wordpress.com/2008/04/27/jim-drakes-windsurf-physics/).

| Board width | Estimated lift-off board speed under the model |
| --- | ---: |
| 60 cm | 13.4 kn |
| 65 cm | 12.4 kn |
| 75 cm | 10.8 kn |
| 88 cm (prototype) | 9.2 kn |
| 100 cm | 8.1 kn |

These estimates hold mass, board shape and trim coefficient constant. They are game tuning values rather than measured real-world thresholds. The prototype includes a displacement resistance hump, an immediate drop in drag on planing, and a lower off-plane threshold of 79 percent of the entry speed. In the controlled beam-reach test, acceleration increases from about 0.58 to 2.25 m/s² upon lift-off. The hull lifts by 17 cm relative to its displacement ride height over a short visual transition, the bow rises, water sound and spray increase and the HUD displays the current mode and lift-off feedback.

The Controls tab in Options allows the primary keyboard bindings to be reassigned, the steering stick and sail trim trigger to be selected, auto trim to be enabled, and defaults to be restored. Changes apply immediately and are saved to the local user preferences. Arrow keys remain fixed steering and trim controls, and previous default A/D steering bindings migrate to the arrows so A can toggle auto trim.

The Swell tab in Options provides adjustable swell height, wavelength, angle from the open sea, tidal height, directional spread, wave-set variation, crest sharpness, spilling crest activity, chop height, chop wavelength, chop spread and surfing assistance. Both the shader and physics use the updated wave spectrum immediately. Wave travel speed and period are derived from the wavelength and the deep-water dispersion relation and are displayed in the menu. Swell settings are saved locally and can be restored independently of controls. Setting both wave heights to zero produces flat water.

The assisted tack now has dedicated footwork and boom-grip animation in `scripts/rider_stance.gd`. The rider steps around the bow side of the mast with one foot planted at a time, turns to face the sail on the opposite side, and swaps leading hands and feet. The initial 1.65-second tack animation duration is a provisional playtesting value.

The assisted gybe has its own sequence in the same script. On the plane, the rear foot leaves its strap and steps across to load the inside rail only during a committed turn from a deep broad reach (150 degrees from the true wind or more, with a turn rate above 0.45 rad/s toward downwind). The front foot remains planted during this step, and ordinary course corrections retain the sailing stance. The Gybe tab in Options makes both thresholds adjustable and saves them to local preferences. Entry angle ranges from 90 to 165 degrees, and the minimum turn rate ranges from 0.05 to 1.10 rad/s (displayed in degrees per second). Restore defaults on this tab resets the gybe thresholds independently. The board banks more steeply into the carve. Approaching a run, the rider opens the rig across the board and adopts an aft, forward-facing stance. Turning through downwind initiates a foot change behind the mast. The old front hand moves to the mast, the old back hand releases, the clew swings via the bow, and the rider catches the new side with the opposite leading hand. The rider then steps forward into the new sailing stance. The 1.75-second animation is a simplified, nonplaning-inspired manoeuvre used at prototype speeds; dedicated planing gybe technique will be refined separately.

The technique draws on the downwind sailing and nonplaning gybe sections of the [Cal Sailing Club guide to windsurfing](https://www.cal-sailing.org/lessons-menu/windsurfing/the-10-step-guide-to-windsurfing?showall=1).

Implemented in `scenes/bay.tscn` and the scripts in `scripts/`. The prototype includes procedural low-poly scenery and equipment, animated sail and rider, wind-relative propulsion, planing, assisted sail changes, wipeouts, wake and spray, speed-dependent chase camera, wind and water audio, and a live HUD.

The water shader and sailing objects share a directional ocean spectrum and game clock through `scripts/water_surface.gd`. Six interacting swells (13–31 m wavelengths) form irregular wave sets, with four modest shorter wind-chop components (3.9–8.5 m). The default swell travels from the open southern sea towards the northern island, with tightly grouped directions. Short wind chop continues to travel downwind. Each component has its own amplitude and phase; offshore travel speed follows deep-water gravity-wave dispersion and the coastal propagation field modifies swell over shallower water. A second harmonic sharpens the actual crests. The dense water grid carries the combined wave geometry; per-pixel surface normals, sky reflections and sunlight highlights represent the changing slopes. Whitecaps form on the high, curved crests of the combined waves, with broken foam spilling down their faces. A sampled 200 m transect has an elevation range of roughly -1.18 to +1.05 m. The board, buoys and wake all track the same surface.

Surf propulsion uses the gradient of the combined travelling swell, projected along the board heading. Gravity adds forward acceleration when descending a face and reduces speed when climbing. The locally active descending wave components determine the estimated swell travel velocity. A provisional hydrodynamic support factor decreases board resistance when the board is descending the face and moving near this speed. Downhill acceleration and drag reduction are multiplied by the arcade surf-effect tuning value (default 2.0). Uphill braking uses ordinary gravity and is reduced according to the climb rate relative to the moving swell, allowing a fast board to overtake crests while retaining momentum. The shorter chop influences visual motion. The HUD reports surfing when this support is active.

Oversheeting adds a sail stall factor to the existing apparent-wind trim model. The rider relaxes their leaning stance as sail power falls. The trim meter prompts the player to ease out when oversheeted.

A controlled smoke-test simulation compares a board starting at 4.2 m/s on a close reach as it catches a descending face in a wave set with the same board and sail in flat water. This is a provisional game-physics tuning scenario. The racing modes, changing wind, more advanced wave effects and sailing technique remain subsequent design work.

The oversheeting and surfing mechanics draw on [Peter Hart's windsurfing masterclass](https://www.windsurf.co.uk/carve-gybing-the-power-and-the-glory/) and the [Exploratorium's explanation of surfing physics](https://annex.exploratorium.edu/the-world/surfing/physics/surfsci2.html).

Run by double-clicking `Play Windrush.command` in Finder, or open `project.godot` in Godot and run the project with F5. The automated gameplay smoke test is `tests/prototype_smoke.gd` and can be run in headless Godot with `--script res://tests/prototype_smoke.gd --fixed-fps 60`.

## Maintaining this design

Use this document as the shared design reference for future threads and agents working on Windrush. Record new design decisions here as they are agreed, and treat proposed mechanics and game modes as candidates for further design and playtesting.

### Freestyle-wave equipment refresh

The board design takes inspiration from the 2027 JP Freestyle Wave 95, measuring 229 × 61 cm, designed for open-water bump-and-jump and small-wave sailing. The five-batten 2027 GA Boost freewave sail provides the reference for the compact rig, diagonal laminate fibres and clew load reinforcement. [JP 2027 design and shaper interview](https://www.surf-magazin.de/en/windsurfing/scene-and-events/update-on-the-jp-freestyle-wave-27-first-impressions-of-surfing-it-and-an-interview-with-shaper-werner-gnigler/) and [GA Boost 2027](https://ga-watersports.com/windsurfing/sails/boost/).

Windrush uses an original white, orange, blue and lime design. The new board mesh is 2.76 × 0.74 m at the stylised rider scale, approximately the reference board proportions. The footwork and rig grip targets are retained, and wake and spray originate at the shorter tail. The existing 88 cm effective physics width and lift calibration are retained for this appearance update. The eventual physical equipment model will need its own tuning.

### Ocean sailing reference

The [Geraldton speed sailing footage](https://www.youtube.com/watch?v=h7bJeJLOQGg) demonstrates the low outboard harness-supported stance, raked-back rig and brief board skips over waves, particularly around 1:42–1:46 and 3:00. The freewave rig now fills on its leeward side and gradually opens the loose upper leech above the boom as apparent wind increases. A shared cloth deformation keeps the sail panels, battens and leech reinforcements aligned. Downhaul-induced loose leech permits progressive twist and gust relief ([Sailworks wave sail rigging](https://www.sailworks.com/revolution-sails.html), [NeilPryde design features](https://www.neilpryde.com/pages/x-series-design-features)). The planing sail opening follows apparent airflow and trim as a visual approximation.

The rider wears a waist harness with a hook and two boom lines. The powered planing stance moves the hips well beyond the windward rail, extends the front leg and slightly bends the rear leg for control. The rig rakes aft and towards the rider, the torso leans away from the sail, and the hands rest lightly on the boom with relaxed arms while the harness line carries the load. The rider shifts weight with steering. During tacks, gybes and depowered carving the lines hang free. The arcade steering and drive coefficients are retained. Board contact sounds are original synthesized short knocks and splashes. Their irregular spacing is driven by board speed, short-wave amplitudes and relative water acceleration along the trajectory; each impact adds a small visual skip. Flat water and displacement suppress the impacts. The sound design follows the player’s description of the characteristic board slap. Audio capture of the reference video was unavailable.

### Continuous sailing audio

The Audio tab offers three styles for playtesting: Open water (balanced airflow and wash), Onboard (deeper turbulent buffeting and more varied gusts), and Board & spray (less wind and brighter water). Independent wind, water and board impact volume sliders are saved locally. Wind now uses two user-supplied recordings, storegraphic-soft-wind-477404 and soundreality-wind-blowing-457954. The source MP3s are prepared as high-pass-filtered, level-adjusted and overlap-crossfaded stereo WAV loops at 22,050 Hz. The layers run at independent playback positions and rates. Apparent wind controls their overall loudness over a 0–34 m/s range, stereo direction and the increasing contribution of the soft whistling layer. Independent irregular gust envelopes vary the wind blend. Water retains its continuously generated filtered noise, controlled by board speed and planing. Existing short board contact impacts remain synchronized to the visual skips. The approach draws on [procedural audio design for wind](https://designingsound.org/2012/06/procedural-audio-an-interview-with-nicolas-fournel/), [noise-based sound design](https://tsugi-studio.com/blog/2024/09/17/design-sounds-from-noise-source-1/) and [Godot AudioStreamGenerator](https://docs.godotengine.org/en/stable/classes/class_audiostreamgenerator.html).

### Rider appearance

The Rider tab in Options provides four outfits: rashguard with leggings (the original prototype look), boardshorts, rashguard with bare legs and boardshorts, and a full wetsuit. The surf cap is independently optional. All outfits share the animated waist harness, hook and boom lines; shorts follow the upper legs through tacks and gybes. Appearance changes apply immediately and are saved in the local preferences. Restore defaults on the Rider tab resets the outfit and cap independently.

### Freeride rig and colour schemes

The single available sail type is now a modern no-cam freeride rig inspired by the six-batten [NeilPryde Ryde](https://www.neilpryde.com/products/ryde). Its taller, broader head, lower full foot, clear window and reinforced clew suit open-water sailing. The Rig tab offers blue, green, yellow and red original colour schemes. The selection updates the sleeve, main panels, accents and boom grip immediately, with the loose-leech deformation continuing across every colour. The clew and boom grip attachment points retain their established positions for the assisted manoeuvres. The rider’s exposed skin uses a warmer suntanned palette across all outfits.

### Occasional spilling crests

Large steep swell sets can now produce short local spilling breakers. The visual onset uses the combined swell height, local crest curvature, and slope of the advancing face as a game approximation of deep-water breaking. A raised white lip rolls forward down the moving crest, emits a small burst of spray, and sheds foam patches that drift more slowly and fade over the next couple of seconds. Gentle or small waves remain unbroken. The underlying shared ocean height field continues to drive surfing and board motion. The Swell tab includes a Spilling crests slider (0–1.5×, default 1×) to tune activity or switch these effects off. The behavior is inspired by [observations of sharp-crested breaking ocean waves](https://journals.ametsoc.org/view/journals/phoc/47/4/jpo-d-16-0187.1.xml).

### Wind-driven whitecaps

Short wind chop and finer moving ripples now carry separate, bright, broken crest foam and small downwind foam trails across the visible sea. The wind whitecap activity follows true wind speed, chop height and the Wind whitecaps slider in the Swell tab (0–2.5×, default 1×). Scattered caps emerge in gentle breezes and coverage increases through 11–16 knots to frequent caps at the current 17.5-knot true wind. This is visual tuning informed by the [Beaufort wind scale](https://www.weather.gov/ajk/beaufort) and the [SurferToday whitecaps explanation](https://www.surfertoday.com/environment/what-are-whitecaps). Zero chop or zero whitecap density suppresses the small wind caps. Larger local spilling swell crests retain their independent activity control.

### Coastal curling waves and wind-ruffled surface

Near the islands, the actual collision shoreline provides a local seaward normal; the coastal propagation field now provides the local depth. Incoming crests can refract shoreward, slow according to shallow-water celerity, and trigger a breaker as estimated wave height approaches local depth. A parametric 3D mesh grows into a raised curved lip, reaches an overhang, then collapses into the existing spray and drifting foam effects. This is a local visual approximation with the underlying height field still supplying sailing height and surf propulsion. The Shorebreak slider adjusts the effect independently of deep-water spilling crests; directly offshore swell does not produce an incoming beach break. [Nearshore breaking criterion](https://geo.libretexts.org/Bookshelves/Oceanography/Coastal_Dynamics_%28Bosboom_and_Stive%29/05%3A_Coastal_hydrodynamics/5.2%3A_Wave_transformation/5.2.5%3A_Wave_breaking).

The wind-ruffled water surface adds five scales of irregularly warped directional ripples to the normal field. Smaller ripples become visible close to the rider while reflections produce finer broken sunlight glints. Whitecap patch edges are warped and broken up at multiple scales to soften the earlier rectangular appearance. Surface roughness in the Swell tab adjusts this texture from 0–2×, independently of swell height and whitecap density. The Swell tab scrolls to accommodate the expanded settings.


### Bathymetry and the first surf reef

The agreed coastal design uses a shared underwater depth field, finite-depth wave propagation, an angled surf reef with a deeper return channel, and adjustable swell direction, period and tidal height. The swell now enters the bay from the open southern sea, independently of the wind-driven chop. The Swell tab measures the swell direction from this incoming baseline. Deep-water wavelengths can range from 12 to 200 m, with the corresponding period, deep-water speed and estimated local wavelength over the reef displayed, and tide ranges from −0.6 to +1.2 m.

`bathymetry.gd` defines the island shelves and an oblique submerged ridge centred at world X/Z (0, −8), running southwest-to-northeast in plan coordinates. Its deliberately tapered crest is approximately 0.9–1.8 m deep at mean tide, with a slightly deeper lagoon behind it and a modest return channel on the eastern side. The crest is more than 60 m from the nearest island across its central rideable section. The seaward slope broadens to 32 m, while the lagoon-facing slope drops away over 18 m. The entire bay now lies on a broad coastal shelf with a 0.035 underwater gradient (approximately 1:29, or 2 degrees), capped at 12 m in the outer ocean. Roughly 100 m from shore the depth is 3.5 m; the reef rises from that shallow shelf, with a modest tapered channel on its eastern side. The sand mesh extends across the shallow tidal shelf and the ocean shader uses the shared depth for tidal foam placement and a broader turquoise colour transition. It produces differently timed breaking sections as incoming swell travels across the angled ridge. The shared 193 × 193 depth and propagation texture stores phase delay, shoaling gain, depth and a depth-limited transmitted amplitude along the incoming wavefront. A directional marching approximation solves the primary swell's finite-depth dispersion and bends the wavefront; the neighbouring swell components share this coastal transform. The CPU uses the same interpolated data as the ocean shader, including the local surface slope, wave propagation velocity, reef water colour and tidal level. Depth-induced energy limitation persists beyond the ridge along both the refracted path and direct incoming column, retaining a wave shadow in the lagoon. Coastal breaker placement prioritizes the offshore reef. Continuous crest-traced curling meshes and whitewater respond to the depth/height ratio and the direction of propagation, leaving a deeper shoulder available to ride. This is a first coastal-wave approximation for playtesting; a fully dispersive, coupled nonlinear breaking-wave solver and fluid collision model remain future refinements.

Research references: [wave dispersion](https://geo.libretexts.org/Bookshelves/Oceanography/Coastal_Dynamics_%28Bosboom_and_Stive%29/03%3A_Ocean_waves/3.05%3A_Wind_wave_generation_and_dispersion/3.5.2%3A_Wave_Dispersion), [refraction and shoaling](https://geo.libretexts.org/Bookshelves/Oceanography/Introduction_to_Physical_Oceanography_%28Stewart%29/17%3A_Coastal_Processes_and_Tides/17.1%3A_Shoaling_Waves_and_Coastal_Processes), [surfing wave geometry and peel angle](https://repository.tudelft.nl/file/File_756a9e18-7124-4434-a4b7-fca6e4054ace?preview=1#page=93).


### Shore-relative wind directions

The Wind tab provides eight presets at 45-degree compass intervals, measured from the northern main beach. Offshore (000°) and onshore (180°) have no port or starboard qualifier. Port cross-offshore, side-shore and cross-onshore are 045°, 090° and 135° respectively; their starboard counterparts are 315°, 270° and 225°. The tack qualifier refers to the windward side of a rider heading out to sea. The default is **starboard cross-offshore (315°)**. A one-degree bearing slider permits adjustment across the full compass and the nearest preset updates accordingly. The wind preference is saved independently; restoring the Wind tab returns to 315°. Sailing physics, apparent wind, sail side, HUD, wind audio, short chop and surface ripples are driven by the chosen true wind. The groundswell spectrum and its propagation over the reef retain their independent direction controls. Reset positions the board on an outward-facing beam reach for the selected wind. Live changes preserve the board's heading and momentum. [Wave-sailing wind terminology](https://witchcraft.nu/wave-sailing-subtleties-the-main-differences-between-side-on-shore-side-and-side-offshore-riding/).

The Swell tab extends the deep-water wavelength range to 200 m (about 11.3 s offshore period). Its readout also estimates the primary wavelength over the mean reef crest at the selected tide. The offshore wavelength specifies the primary component; shorter and longer neighbouring components form wave sets. As a wave shoals at fixed period its local wavelength shortens, so the spacing over the reef is smaller than the offshore input. [Finite-depth wave dispersion](https://geo.libretexts.org/Bookshelves/Oceanography/Coastal_Dynamics_%28Bosboom_and_Stive%29/03%3A_Ocean_waves/3.05%3A_Wind_wave_generation_and_dispersion/3.5.2%3A_Wave_Dispersion).


### Continuous breaking crests

Playtesting with large swell revealed that the previous short randomly spawned curling patches did not convey an actual wave breaking along its length. The combined swell now has a smooth water-depth-dependent crest and trough limit, evaluated identically by the board physics and the ocean vertex shader. The underlying wave face stays steep ahead of a break while the crest cannot remain an unrealistic high wall in shallow water. The raw combined set drives breaking onset, including the local wave height/depth ratio and steepness of the resolved swell. In `coastal_lips.gd`, adjacent wave transects locate actual crest maxima and attach a continuous curved lip across connected breaking sections, tapering as the crest reaches deeper water. Each profile joins the water at the rear, rolls forward into a downward-curving foam tongue and advects with its local wave velocity between mesh updates. The shader adds aerated foam down the advancing face. The existing localized events supply spray and drifting foam behind the continuous lip. The new geometry and underlying depth-limited height are procedural approximations; the board samples the shared height field beneath the overhanging visual lip. The user's 2.4 m, 40 m swell configuration produced connected breaking lines approximately 90 m long in local headless geometry sampling. Visual appearance and real-time render performance remain subject to playtesting.

### Wave jumps and landings

The game now supports natural ramp takeoffs and a timed **Space / DualShock Circle** pop. Space is rebindable as Jump / pop in Controls. The board must be planing at at least 6.3 m/s (about 12 knots), climbing a real rising swell face. Sampling the combined traveling swell across approximately a board-length trajectory estimates upward contact velocity and the curvature as the water falls away. Natural takeoff occurs when a sufficiently fast climb reaches a crest curving away faster than gravity can maintain contact. A pop request is buffered for 0.65 s and lowers the required ramp curvature while adding a small upward impulse. Flat water, displacement, wipeouts and assisted manoeuvres cannot produce a jump.

Flight uses a world-space vertical position and velocity under 9.81 m/s² gravity, with reduced horizontal drag and steering authority. Bounded aerodynamic lift from wind pressure on the exposed board underside and the loaded, raked sail reduces the effective downward acceleration. The board no longer gains propulsion from the wave or leaves a planing wake during flight. The rider releases the harness, keeps both feet in the straps, pulls the knees into a compact tuck, sheets in and rakes the rig back. The windward rail rises approximately 28 degrees at peak tuck to expose the board underside. Near touchdown the rear leg extends, the nose remains slightly up for a tail-first landing, and the sail eases only slightly before blending back into the sailing pose. The camera follows the rider. The HUD reports height above the moving water. On recontact, the relative vertical velocity determines the landing slap, spray, vibration and speed loss. A sufficiently severe impact produces a Hard landing wipeout; ordinary landings are assisted and can retain planing. The wake resumes as a new connected segment after the flight. Reset, shoreline collision and wipeout clear the airborne state. These takeoff and landing coefficients are provisional playtesting values.


The revised jump animation follows the player's supplied seven sequential screenshots from the takeoff near 0:44 in [Windsurfing Trip to Western Australia](https://www.youtube.com/watch?v=wl7dKoEFX4c&t=44s). The rider hangs in a compact seated tuck outboard while the board pitches nose-up, then pulls the tail underneath the hips. The mast lays over toward the sailor to approximately 52° from vertical in the full tuck, independently of the board's pitch and roll, and returns towards vertical for landing. The animation uses two-bone knee and elbow positioning with anatomical target lengths, bounded reach corrections, the original strap and boom targets, and a smooth transition from the sailing stance through launch, tuck and landing. The deeper full tuck positions the hips further outboard and about 12 cm below the deck, with both feet still in the straps. The torso reclines under the tilted rig during the tuck and rises for landing. The head follows the reclined torso and retains clearance from the sail on both tacks, including the cap; the hands draw slightly closer together along the boom while the rig lifts away from the body, allowing both arms to extend naturally. The ocean shader retains its procedural lighting and receives directional sunlight shadows from the animated rider, board and rig, using the existing sun and the displaced water surface. Technique references verified independently: [Dale Cook, windsurf jumping](https://www.sailworks.com/hang-time-with-dale-cook-windsurf-jumping-tips), [Jem Hall, jumping phases](https://www.windsurf.co.uk/jem-hall-jumping-phases/) and [Pritchard Windsurfing, jumping tips](https://pritchardwindsurfing.com/pw2020/jumping-tips). The airborne trim assist maintains 80–98% sheeting according to tuck phase and the HUD displays the corresponding target. The provisional air-lift coefficient is capped at 3 m/s² and varies with apparent airflow, board bank, tuck, sail loading and the upward projection of the tilted rig.

### Reference for the next wave refinement

The player supplied [this short example of a well-formed breaking wave](https://www.youtube.com/shorts/4at2mz4yFp4) for the next coastal-wave pass. Review the crest shape, progression of the breaking line, lip and whitewater against Windrush's current wave geometry when that pass begins. The reference is recorded for later review; no new wave design decision was made from it yet.

### Coastal rendering performance

Playtesting reported lag close to the islands. With the player's saved 2.4 m swell, 80 m offshore wavelength and −0.6 m tide, a 60 Hz headless probe isolated the breaking-wave effects. The original average per-update CPU cost was 8.10 ms near the eastern beach and 9.67 ms over the reef, with 95th-percentile costs of 18.87 and 26.25 ms respectively. The revised implementation measured 2.03 ms and 3.33 ms averages (4.49 and 8.59 ms at the 95th percentile) in the same scenarios with identical sampling bounds and settings. These are CPU timings of the breaker update, not GPU or overall game frame times.

The new crest tracer spreads each search across six-lane increments and publishes completed crest topology together with the corresponding mesh. Indexed curl and foam meshes reuse each vertex. Foam motion and elevation use the shared `water_surface.gdshaderinc` on the GPU, while the CPU only updates patch shape at 30 Hz; the shader advects the geometry smoothly between updates. Ocean vertex shading supplies the smoothly interpolated coastal gradients, reducing per-pixel texture fetches while maintaining the same wave elevation and phase. Phase-only CPU interpolation avoids fetching unused channels when finding local wave velocity. Static shore scenery is combined by material per island, reducing 261 separate mesh instances to 21 batches while retaining 18,066 triangles and correctly transformed normals. Gameplay wave sampling, player physics, swell settings and crest scan bounds are retained. Verify the real rendered frame rate on the Mac during playtesting.

### Plunging barrels

The breaking crest trace now distinguishes spilling crests and plunging sections using the local depth, incoming wave height, and a surf-similarity estimate based on seabed slope and offshore wave steepness. The steeper reef and sandbank faces can develop a continuous pitching lip with an open air cavity beneath it. A local deformation raster lowers the wave face inside the pocket. A continuous profile extends from the rear shoulder through the pitching lip and inner wall to the trough, using the ocean material for consistent chop, foam and reflections. The original shaded ocean remains beneath the lip, filling the floor of the tube. The board samples the raster when surfing; a low closing lip can cause a wipeout. Smaller waves continue to spill, and the Swell tab's Plunging barrels slider controls the activity (0–1.5×). The geometry is generated near the rider and advects between updates. The barrel geometry and collapse remain procedural approximations; full fluid/rig collisions are a future refinement. See [Surf Life Saving Queensland's wave classification](https://lifesaving.com.au/safety-info/waves).

### Wind-shaped crests and detailed whitewater

The mean wind's component along the primary swell direction, scaled by its phase speed, modifies the bound harmonics of the swell. Following wind pitches the crest forward and lowers the depth-limited breaking threshold. Opposing wind increases crest sharpness, allows a steeper face before breaking, and favours a wider plunging lip. Crosswind has little influence on this crest response. Wave propagation direction, wavelength and frequency retain their independent swell controls. The profile and its derivatives are shared between board physics and ocean shading. The coefficients are adjustable playtesting approximations informed by [Douglass (1990), Influence of Wind on Breaking Waves](https://doi.org/10.1061/(ASCE)0733-950X(1990)116:6(651)), [Feddersen and Veron (2005), Wind Effects on Shoaling Wave Shape](https://falk.ucsd.edu/pdf/feddersen_veron_jpo2005.pdf), and [Cross-shore wind-induced changes to field-scale overturning wave shape (2023)](https://www.cambridge.org/core/journals/journal-of-fluid-mechanics/article/crossshore-windinduced-changes-to-fieldscale-overturning-wave-shape/4236FD21F9A9EA5AFCF6ED8966B93596).

A seamless 2048 × 2048 whitewater texture supplies warped patch boundaries, fine cellular foam and grain to chop caps, spilling crests, shoreline foam and plunging lips. It is imported losslessly with mipmaps and sampled in world space. Crest and wind masks still determine when each patch becomes whitewater. Recreate the texture with `python3 tools/generate_whitewater.py` (NumPy).

### Tidal streams

The Tide tab stores per-location flood, ebb, slack or automatic-cycle preferences. The nominal mixed semidiurnal cycle is approximately 12 hours 25 minutes, with an adjustable accelerated cycle and a manually selectable phase. The independent tidal-height control in Swell still sets bathymetry and shore depth. Shearwater defaults to a southward ebb with a 3-knot peak, adjustable up to 6 knots at the player's request. Flow fades over shallow margins, shoals and the ocean outside the barrier island. The Shearwater flood runs north through the lagoon and ebb runs south towards the Seaway. This is a channel-based approximation using the game's modelled depths, informed by [Maritime Safety Queensland tidal-stream information](https://www.publications.qld.gov.au/dataset/3431494f-1e66-4a7a-9829-bac28fc12755/resource/7e726873-c537-42dc-a51f-cbb4f03c0606/download/southport_ppm_master_november_2023-sec-3.pdf) and [Mirfenderesk and Tomlinson's tidal-inlet study](https://research-repository.griffith.edu.au/server/api/core/bitstreams/721fc513-251e-59de-bfad-55c397acda2e/content).

Board velocity over the ground is its velocity through the water plus local tidal velocity. Apparent wind uses the ground velocity, while planing resistance uses water-relative speed. NPCs sample their own local tidal stream and wakes drift with the water. The HUD gives GPS speed, water speed and local current magnitude and direction. The shared wave field integrates the player's local current into its phase continuously and applies a bounded per-component amplitude response to opposing and following currents. These wave-current coefficients approximate the effects of wave action for arcade play, including taller waves when travelling against the tide. See [Wave–Tide Interaction for a Strongly Modulated Wave Field](https://journals.ametsoc.org/view/journals/phoc/53/3/JPO-D-22-0166.1.xml).

The Swell tab now shows the incoming swell direction as a 0–359° compass bearing, with eight compass presets and fine adjustment. Island Bay and Shearwater default to swell from the south (180°), while the Broadwater defaults to swell from the east (90°). Existing map-relative saved offsets remain compatible across the expanded range.

### Wind shadows

Wind now weakens downwind of terrain, approximate coastal woodland and the Bayview Harbour towers. A direction-aligned shelter field is baked when the true wind bearing or location changes. Taller obstacles generate longer wakes, with gradual recovery and lateral mixing. Land cover is approximated from terrain elevation and the existing coastal scenery areas. The recovery scale is inspired by [windbreak observations](https://ask.ifas.ufl.edu/publication/FR289), which describe meaningful shelter over distances of roughly ten or more obstacle heights. The wind-shadow model is an arcade-scale approximation.

Player and NPC true wind use the same stationary shelter field as the ocean shader. Gusts continue to advect through sheltered areas, while the local wind reduction softens ripples, suppresses whitecaps and changes the reflected light. The Wind options include a separate toggle and strength control, saved per location. The HUD displays the percentage reduction in the lee when it becomes significant.

### Coastal phase continuity

The accumulated coastal propagation delay now stays continuous at the outer edge of the bathymetry field. Depth and amplitude still blend into offshore conditions. This avoids artificial compression and reversed propagation where the previous phase fade forced accumulated delay back to zero. Wave geometry in the distant coarse mesh filters out wavelengths that its grid cannot accurately resolve; analytic surface shading retains the visible wind texture. The camera remains above the moving surface in both chase and surf views.

### Energy loss after breaking

Spilling events and collapsing sections of continuous reef crests record local energy loss in a bounded, moving field. The loss ramps up through the collapse and follows the individual crest until the spent wave leaves the local simulation area or reaches land. Remaining swell amplitude is proportional to the square root of remaining energy; the local wind chop is independent. The player, NPCs and ocean displacement use the same field. The rendering adds textured whitewater where the swell has spent its energy. Adjacent unbroken crests continue travelling and can break independently. The **Breaking energy loss** control in Swell options defaults to 90% for a strong breaker.

### Offshore island group

The original island bay now has three additional tropical islands approximately 500–600 m from the launch area, to the southwest, east-southeast and southeast. Their beaches, palms, rocky edges, collision boundaries, shallow shelves and wind shadows use the shared island terrain model. The offshore shelves are narrower than the original gradual bay shelf, keeping open sailing water between the islands. The coastal propagation field covers the whole group at its original 3 m sampling resolution.
