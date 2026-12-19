# How to capture a scene for Spirula Studio

**Short version:** shoot a still subject in even light from overlapping angles, build a dataset in Spirula Studio, match splat count and colour detail to your subject and graphics card, and keep **View > Enable 3D** ticked on a 3D screen.

Spirula Studio turns photos or video into a 3D Gaussian splat, built from thousands of tiny, soft, coloured ellipses ("splats") that blend from any angle.
Steady light, sharp focus and patient movement matter more than expensive gear.
To practise first, open **File > Open an example... > Prepare training from 16 images**.

## What you need

Use a phone or camera that can lock exposure and focus, a still subject, and Spirula Studio on a computer with a supported graphics card.
Spirula Studio handles extraction, camera alignment, masking and training itself, so no other tool is needed.
Start with one textured subject, such as a plant pot or park bench, before trying a room.

## Light, lens and shutter

Shoot in soft, even light, such as an overcast sky or diffused indoor light.
Direct sun casts moving shadows and glare that turn into cloudy wisps.
Lock white balance, ISO and exposure manually when possible so colour and brightness stay steady.

Use a fast shutter speed so frames stay crisp, because motion blur turns edges into haze.
Avoid wide lenses below about 35 mm equivalent on ordinary cameras, as heavy edge bend hinders alignment.
On a phone, stay on the main lens without zooming, and stand slightly further back (or narrow your aperture) so the whole subject stays sharp.

## Moving through the scene and coverage

Walk around the subject in overlapping rings at eye level, higher and lower.
Step sideways rather than turning in place, creating parallax (near objects shifting more than distant ones) so Spirula Studio can measure depth.
Overlap every surface across neighbouring shots, keeping your shadow, bystanders and swaying plants out of frame.
Walk around tabletop objects instead of spinning them against a fixed room; on a turntable, mask out the background before training.

## Matte against shiny objects

Matte, textured surfaces (stone, brick, bark, fabric, wood) align easily because their colour stays constant from every angle.
Glossy plastic, polished metal, glass, mirrors and blank walls change appearance as you move, giving alignment fewer points.
Cover nearby matte structure thoroughly around glossy parts to lock cameras; shiny subjects also need fewer splats when training.

## How many pictures, and video against photos

Still photographs give sharper edges than video, especially in crisp bursts with a fast shutter.
No fixed number is right: what counts is that every surface appears in several neighbouring shots.
For one object, more than about 1,500 pictures adds nothing, because near-duplicates slow alignment and fill video memory without adding views; thin extra burst shots before importing.

Video works when time is short if you move slowly with a fast shutter.
Spirula Studio can automatically pick the sharpest frame from each short window of video.

## Bringing the pictures into Spirula Studio

1. Open Spirula Studio and click **Create Dataset from Photos or Video...** (or **File > New Dataset...**).
2. Click **Add photos...** for a photo folder, or **Add video...** for clips.
3. For video, trim shaky ends in the preview with **Play**, **Pause**, **Start here** (`I`), **End here** (`O`) and **Whole video**, then set the rate beside each clip (default `2` frames per second, shown as `2 fps`; lower values keep fewer frames).
4. For stills, check **Photos into the dataset** (default **Copy, re-encoded as JPEG**); pick **Copy them** or **Leave them where they are** to skip re-encoding.
5. Choose a separate output dataset folder with **Browse...**.
6. Under **Settings**, leave **Quality** on **High (recommended)**, **Camera / lens** on **OpenCV**, **Camera sharing** on **One camera per folder** and **Image matching** on **Automatic** for a single-lens capture.
7. Tick **Skip blurry frames** (default **Blur threshold** `8` pixels, shown as `8 px`) if shots look soft, and optionally raise **Skip similar frames** above `0` to drop near-duplicates.
8. For video, optionally tick **Adapt the rate to the motion** so turns keep more frames than pauses; **Sharpness window** (default `3`; it appears only after you open the **Advanced** section) picks the sharpest frame per group.
9. Click **Create Dataset** and wait for reconstruction to finish.
10. Check **Frames**, **Sharpness** (video only), **Features**, **Match map** and **Model** for a smooth camera path, then click **Open in Trainer**.

## Training the scene

Check the camera and starting-point count at the top of the Trainer sidebar (the **Cameras** and **points** summary).
Under **Preset**, **General purpose (3dgs)** suits most scenes; for one centred object, **Centered object (centered-object)** lowers **Max splats** to `200000` and enables background masking when masks exist.

Under **Basic Options**, verify **Output folder** (default: the dataset's `outputs` folder) and, if you like, enter a **Run name** (left empty, the run is named after the dataset and the time).
Leave **Training steps** at `30000`, **Primitive** on `3dgs`, **Bilateral Grid color correction** and **PPISP color correction** ticked (smoothing small exposure and colour shifts), and **Calibration correction** on `basic`.

Three settings balance detail against video memory:

- **Max splats** (default `1000000`): limits total splats.
  For glossy subjects (glass, chrome, varnished paint), enter a smaller limit near your starting point count (for example `100000` to `250000`) so fewer, larger splats keep reflections smooth instead of speckled.
  For detailed matte scenes (foliage, brick, stone), keep `1000000` or more if memory allows.
- **Color detail (SH)** (default `3`, range `0` to `4`): sets the spherical harmonics degree, which governs how colour and shine vary by viewing angle.
  Keep `3` for reflections, lower towards `0` on matte scenes to cut video memory and file size, and avoid `4` because many viewers lack support.
- **Video memory and resolution**: watch **OOM risk: low**, **OOM risk: medium** or **OOM risk: high** (OOM means out of memory) on the memory bar, and hover for **Biggest savings at the peak**.
  When risk is medium or high, drop **Image resolution** from **native** to `1/2`, cap **Maximum image side** (default `0`, no cap), or lower **Max splats** and **Color detail (SH)**.

Click **Start Training**.
When training ends, Spirula Studio saves `<run>.ply` and `<run>.tar` automatically in a folder named for the run inside **Output folder**, with no export step.

## Reading the result and fixing poor geometry

Orbit **3D view** while training runs, using **live** for updates and **cameras** for camera poses (both ticked by default) and **Reset view** to recentre; if the view stays empty after training, set **center** to `point cloud median` and press **Reset view** again.
In **Metrics**, the plot defaults to **PSNR** (right-click for **SSIM**, **Loss** or **Loss (log)**), and the summary beneath always prints splat count, PSNR, SSIM and loss.
Higher PSNR and SSIM mean closer matches to your photos, though high camera-view scores can still hide stray wisps ("floaters") seen off-path.

Switch to **Images** to compare **Photograph** against **Render** using **Separate images** or **Blend**, with **Error map** ticked so **Detail error** marks mismatches.
If surfaces look hollow, bent or noisy:

- Raise **Floater suppression** (default `off`) to `mild` or `moderate`; keep `strong` for stubborn noise, as it can soften thin detail.
- On the dataset screen, tick **Estimate depth and normals** for **Normal maps** (surface direction) and optional **Depth maps** (surface distance) using **Geometry model** **MoGe-2 base** (**Get the geometry model** once), click **Update Dataset**, and re-train with **Use dataset normal maps** (and optionally **Use dataset depth maps**) ticked.
- Open **Edit Reconstruction** on the dataset screen if stray cameras drifted off-path.

## Seeing it in 3D

Open **View** and make sure **Enable 3D** is ticked to see the scene, or any `.ply` opened via **File > Open a Splat File...**, in stereo 3D.
Spirula Studio sends full side-by-side eyes to the desktop, so it works on 3D TVs and projectors, VR headsets, glasses-free 3D displays, any monitor with red-cyan glasses, and a plain 2D monitor without any change.
With it ticked, **Render width per eye** (default `1024` pixels) appears under **View**; open **View > Display Settings** for your 3D screen's format, eye order and depth limits.

## Going further

- **360-degree footage:** choose **360 camera (360-camera)** under **Preset** on both screens, pick **Perspective views** or **Equirectangular panorama** under **Unwrap into (360 video)**, and mask out the operator.
- **Masking moving objects or turntables:** tick **Remove moving or unwanted objects** (with **Hide masked areas from the reconstruction too** ticked), click **Get the model**, test via **Try the mask...**, fix misses in **Correct Masks** (**Pen** and **Propagate**), and pick **Ignore distractors** or **Cut out background** under **Mask mode**.
- **Denser starting points:** tick **Enable dense reconstruction** (**Get the dense matching model** first), then choose **Dense cloud** under **Starting points**.
- **Stopping and resuming:** use **Pause** to inspect, or **Stop** then **Stop and Save** to resume later via **File > Resume Training...**.

## Credits

- Capture and training method adapted in our own words from Andrey Lebrov's video: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Spirula Studio's own steps checked against Olli Huttunen's three-part tutorial: [Part 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Part 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Part 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio is by Harry Chen (`harry7557558`), released under the GNU General Public License v3.0 (GPL-3.0).
