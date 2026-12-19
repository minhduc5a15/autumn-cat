# Autumn Cat

A small real-time 3D desktop companion based on the original Autumn Cat drawing and Blender V4. The ginger kitten and frog hat follow your pointer. When the pointer rests for seven seconds, the kitten closes its eyes. The butterfly stays on the hat.

## Run on Ubuntu 24.04

Use a native Godot 4.4+ executable with OpenGL 3 support. No Blender, Python or elevated privileges are needed to run the pet. From a terminal:

```sh
git clone https://github.com/minhduc5a15/autumn-cat.git
cd autumn-cat
sh run.sh
```

If Godot is outside PATH, use `GODOT_BIN=/absolute/path/to/godot sh run.sh`. The launcher prefers X11 through XWayland when DISPLAY is available. Your desktop session remains Wayland. Native Wayland without the extension only tracks inside the window. XWayland may lose pointer updates over native apps.

- Left click the head to bounce and spread the paws. Tap a paw to make it pull back.
- Drag to move. The feet swing during pickup and the body springs on release.
- Approach from the left or right to trigger a swat. Move the pointer away before approaching again.
- Stop moving for seven seconds to watch the cat knead, stretch, then rest. Sleep starts at 32 seconds. Move the pointer to wake the cat.
- Double-click with the left button to jump once. Middle-click to cycle through Idle, Walk, Run, Jump, Dance, Sleep, Stretch, Kneading and back to Auto. Walk and Run play in place.
- Start in a specific loop with `sh run.sh -- --clip=Dance`. Names are case sensitive.
- Right click the kitten to quit, or press Escape while focused.
- The window uses an approximate input polygon. Transparent gaps inside it can still intercept clicks.

## V8 desktop behavior

Auto mode starts by default. Close the old pet with a right click before restarting. No extension update is needed.

- Focus the pet and press **B** to return to Auto and play the butterfly chase. The butterfly leaves the hood, dives toward a paw and returns. The cat tracks it and jumps. Dragging interrupts the scene.
- Stroke horizontally over the forehead without pressing any buttons. The kitten leans into the stroke and closes its eyes. Hold the left button to drag as usual.
- In Auto the cat occasionally plays with the butterfly or takes a short walk while the mouse is active. A fast horizontal pointer movement can trigger a short run. Movement stays within 220 pixels horizontally of the starting or last dragged position and the current work area. The cat rests when you leave the mouse still.
- Run `sh run.sh -- --stay` to keep the window stationary during play. You can still drag it. Automatic window travel uses X11 or XWayland, the default launcher path on Ubuntu with DISPLAY set. Native Wayland keeps the window stationary. Middle-click previews always play in place.

## Optional global tracking on GNOME Shell 46

Check `gnome-shell --version`. On GNOME 46 install the local extension as your normal user:

```sh
sh install-gnome.sh
```

Log out and back in once, then run from this directory:

```sh
gnome-extensions enable autumn-cat@minhduc5a15
sh run.sh
```

The extension pins one matching window in the lower right and reads the global pointer at 25 Hz while that window exists. It writes just the latest timestamp and normalized direction to `$XDG_RUNTIME_DIR/autumn-cat-PID`. The file is removed on close or disable. There is no network service or pointer history. Only install reviewed extensions, as they run inside GNOME Shell. Use a native executable rather than a sandboxed package so the app and Shell see the same runtime directory.

To remove the extension, close the pet first:

```sh
gnome-extensions disable autumn-cat@minhduc5a15
gnome-extensions uninstall autumn-cat@minhduc5a15
```

## Development

`godot --headless --script test.gd` checks all eight clips, transitions, paw reactions, asset loading and gaze. Tested headlessly on Godot 4.8. GNOME Shell integration, compositor transparency, scaling and dragging still need a live desktop check.

`cat.glb.gz` contains eight low-poly mesh groups with baked vertex colors. Decompress it with `gzip -dc cat.glb.gz > cat.glb` to inspect in a 3D editor. The optional build script requires the original Blender scene, which is not distributed here:

```sh
blender -b /path/to/Autumn-V4.blend -P tools/bake.py
```

Animation runs in Godot. V5 builds relative blend shapes once on startup. The shoulders follow the head with a delay, the chest expands and reaches, the belly squashes on click, and the tail curls independently. The torso shapes leave paw motion to the leg rig. Tune these motions in `motion.gd`. The forest, flying sequence and Blender camera are omitted.

### Autumn palette (V5.1)

Edit the SVG source in `coat.svg.txt` to adjust the fur stripes, chest, olive hood, butterfly and ink colors. The text suffix lets the launcher read the SVG directly without a Godot editor import. Godot rasterizes it once at startup. The GLB retains the original Blender colors as region identifiers. `coat.gd` assigns UVs before the V5 blend shapes are built, so the pattern follows the moving skin. The unshaded albedo texture supplies the display colors. When exporting a PCK, include `*.txt` and `*.gz` as non-resource files.

### V6 leg rig

At startup the fused V4 body is replaced with the skinned mesh from `paws.glb.gz`. Blender generates nine bones (one root plus an upper and lower joint for each leg). The L/R labels mean left and right as viewed from the front. The Godot runtime combines skinning with the existing four torso blend shapes. The V5.1 texture coordinates are assigned before deformation.

- Tune gestures, reach thresholds, sway and recoil in `paws.gd`.
- Rebuild just the leg asset with Blender 4.3 from the repository root using `blender -b --factory-startup -P tools/rig.py`. The original Blender scene is not needed for this step.
- Paw clicks use four approximate zones at the bottom of the window. Native drag and release events depend on the desktop compositor.

### V7 Blender animation

Close the previous pet with a right click before restarting. The GNOME extension is unchanged.

The Blender source has a single 480-frame timeline at 24 fps. Press Space to play it. Markers at frames 1, 98, 123, 140, 177, 250, 347 and 408 start the eight clips in the order above. Keep the object names and those clip markers when editing. With the separate V7 Blender source, rebuild from the repository root using:

```sh
blender -b /path/to/Autumn-Cat-V7.blend --python-exit-code 1 -P tools/clips.py
```

This writes a standalone Autumn-Cat-V7.glb with eight named animations and a motion-only clips.glb.gz. Only the latter is needed alongside the existing pet assets. In clips.gd, AnimationPlayer blends the sampled poses over 0.2 seconds. In cat.gd, live gaze and paw reactions modify the resulting pose. Vertical root travel is scaled to 55% on desktop to keep the butterfly inside the window.
