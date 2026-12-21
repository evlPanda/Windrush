# Windrush

*One more run. The tide's right and it's still blowing.*

![Windsurfer carving beneath a breaking turquoise wave](design/screenshots/reef-break.png)

You know the drill. Wake up in the van, stick your head out, see the trees bending and forget about breakfast. There's salt on everything you own, the wetsuit smells questionable, and you've already worked out which sail you're rigging.

That's the feeling behind **Windrush**, a little arcade windsurfing game for anyone who's ever chased a forecast halfway down the coast.

The graphics are straight out of a childhood spent playing Nintendo. The sailing is inspired by the real thing. Sheet in, hook in, get into the straps and feel the board pop onto the plane. Find a clean swell, bear away a touch and see how long you can stay on the face. Hit the next ramp and send it.

## Five seconds of send

Six little slices of actual gameplay. Click any loop for the full-size 720p video.

| Blasting across the bay | Rail-to-rail carve gybe |
| :---: | :---: |
| [![Planing at 25 knots across turquoise water](design/clips/01-blasting.gif)](design/clips/01-blasting.mp4) | [![Carving through a gybe in open water](design/clips/02-carve-gybe.gif)](design/clips/02-carve-gybe.mp4) |
| **Sending it off a ramp** | **Out on the reef** |
| [![Launching off a real travelling swell](design/clips/03-wave-jump.gif)](design/clips/03-wave-jump.mp4) | [![Sailing amongst breaking waves and whitewater](design/clips/04-reef-surf.gif)](design/clips/04-reef-surf.mp4) |
| **A southerly at Shearwater** | **Island hopping** |
| [![Blasting alongside another sailor at Shearwater](design/clips/05-shearwater.gif)](design/clips/05-shearwater.mp4) | [![Sailing towards a new offshore island](design/clips/06-island-hopping.gif)](design/clips/06-island-hopping.mp4) |

## Pick your spot

- **Island Bay** — turquoise water, a tropical coastline, three offshore islands and a reef break to play on. Best place to go looking for a proper wave.
- **Gold Coast Broadwater, Queensland** — launch off Broadwater Tourist Park in a 17-knot northeasterly and blast across the channels.
- **Shearwater, Runaway Bay** — a 20-knot southerly, metre-high swell, mangroves on Crab Island and the long run past South Straddie. There's even a rigging park and the Bayview Harbour towers.

The Gold Coast maps use adapted real-world terrain data, with modelled bathymetry and stylised scenery.

![A windy afternoon sailing at Shearwater on the Gold Coast](design/screenshots/shearwater.png)

## The good stuff

- Apparent wind that shifts forward as you pick up speed. You'll want to keep sheeting in.
- A proper pop onto the plane, harness stance, assisted tacks and carve gybes.
- Travelling gusts, chop, whitecaps, shoaling waves and breaking reef surf. Get the line right and the swell will give you a little extra send.
- Wave jumps, with the board and rig tucked up in the air.
- A surf camera that swings around to the shoreward side when you're riding a wave.
- Wind from 10 to 50 knots, adjustable swell, tide, gusts and even the sun's position for the date and time you choose.
- A few sail colours and rider outfits. Boardies and a harness will do nicely.

![Rider carving along the wave face from the surf camera](design/screenshots/surf-camera.png)

![Windsurfer hanging beneath the boom in a jump](design/mid-jump-hanging.png)

## Get out there

The latest free-sailing prototype, **v0.1.1**, is built for macOS and Windows. Each release includes a source commit ID and SHA-256 checksums for the downloads.

**[Download Windrush](https://github.com/evlPanda/Windrush-Releases/releases)**

The latest development version is in this repository. It's still early days, so expect the occasional spectacular stack and plenty of tweaking along the way.

### Controls

| Action | Keyboard | DualShock 4 |
| --- | --- | --- |
| Steer | Left / Right arrows | Left stick |
| Sheet in / out | S / W | Right trigger |
| Toggle auto trim | A | Cross |
| Jump / pop | Space | Circle |
| Zoom in / out | Z / X | |
| Restart | R | Triangle |
| Options | Esc | Options |

Everything starts with free sailing. Play around with the wind, swell and camera in Options, find a setup you love, and see what you can get out of it.

## Under the bonnet

Built with standard **Godot 4.8** and GDScript using the Compatibility renderer.

To run the latest development version, clone this repository, open `project.godot` in Godot and run the game. On macOS, `Play Windrush.command` also launches the project if Godot is installed in Applications.

macOS and Windows export presets are included. Install the matching Godot export templates to build a standalone executable.

For the curious, there's a [game design document](design/README.md), [terrain data attribution](assets/maps/Broadwater-Source.md) and [third-party notices](THIRD_PARTY_NOTICES.txt).

## Got a few miles on the water?

I'd love to hear how it feels underfoot. Is the board coming onto the plane at the right moment? Does the rig feel loaded on a broad reach? Can you hold a rail through a gybe? Are those waves worth driving all night for?

Share your thoughts, bugs and favourite sailing spots in [GitHub Issues](https://github.com/evlPanda/Windrush/issues).

See you out the back. 🤙
