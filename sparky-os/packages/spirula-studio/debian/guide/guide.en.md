# How to capture a scene for Spirula Studio

**Short version:** shoot a still subject in even light from overlapping angles, build a dataset in Spirula Studio, match splat count and colour detail to your subject and graphics card, and keep **View > Enable 3D** ticked on a 3D screen.

Spirula Studio turns photos or video into a 3D Gaussian splat, built from thousands of tiny, soft, coloured ellipses ("splats") that blend from any angle.
Steady light, sharp focus and patient movement matter more than expensive gear.
To try the workflow before shooting your own scene, open **File > Open an example... > Prepare training from 16 images**.

![Six numbered cards linked left to right by arrows: cameras ringing a subject, photos and video entering a folder, sparse points and camera pyramids, overlapping splat ellipses with a progress bar, three comparison panes with a check lens, and a side-by-side 3D display.](graphics/01-workflow-six-steps.svg)
*1: walk around the subject; 2: add photos or video to a dataset; 3: reconstruct and check the camera path; 4: train the splats; 5: inspect photo, render and error; 6: view in 3D with View > Enable 3D. Spirula Studio runs steps 2 through 6 in one program.*

## What you need

Use a phone or camera that can lock exposure and focus, a still subject, and Spirula Studio on a computer with a supported graphics card.
Spirula Studio handles frame extraction, camera alignment, masking and training itself, so no other tool is needed.
Start with one textured subject, such as a plant pot or park bench, before trying a room.

## Light, lens and shutter

Shoot in soft, even light, such as an overcast sky or diffused indoor light.
Direct sun casts moving shadows and glare that turn into cloudy wisps.
Lock white balance, ISO and exposure manually when possible so colour and brightness stay steady.

![Three numbered lighting panels: panel 1 (solid frame, checkmark) shows soft overcast rays evenly lighting a pot; panel 2 (dashed frame, cross) shows direct sun casting glare and a hatched shadow; panel 3 (dashed frame, cross) shows a photographer's shadow crossing the pot.](graphics/02-lighting-even-vs-hard.svg)
*1: soft, even overcast or diffused indoor light keeps colours steady; 2: direct sun or one hard lamp casts stark shadows and bright glare; 3: light behind you throws your own shadow across the subject as you walk. Shoot in soft, even light and keep your shadow out of frame.*

Use a fast shutter speed so frames stay crisp, because motion blur turns edges into haze.
Avoid wide lenses below about 35 mm equivalent on ordinary cameras, as heavy distortion near the edges hinders camera alignment.
On a phone, stay on the main lens without zooming (avoid the ultra-wide lens); stand slightly further back, or narrow the aperture on a camera, so the whole subject stays sharp.

![Two comparison panels: left (solid frame, checkmark) shows a narrow shutter pulse (1) producing a sharp pot with crisp corner dots (2); right (dashed frame, cross) shows a wide hatched shutter window with a moving camera (3) producing smeared ghosted edges (4).](graphics/03-shutter-sharp-vs-blur.svg)
*1: brief exposure from a fast shutter; 2: crisp edges that keep alignment points clean; 3: long exposure from a slow shutter while moving; 4: smeared edges that turn into haze. Use a fast shutter speed so every frame stays crisp.*

## Moving through the scene and coverage

Walk around the subject in overlapping rings at eye level, higher and lower.

![Two views of walking around a subject: left top-down view shows a pot at the centre (1) inside a circle of eight cameras aimed inward (2); right side view shows three rings around the pot at high (3), eye-level (4), and low (5) heights.](graphics/04-orbit-three-rings.svg)
*1: still subject at the centre; 2: full circle around the subject from above with every shot aimed inward; 3: high ring angled slightly down; 4: eye-level ring; 5: low ring angled slightly up. Walk completely around the subject in overlapping rings at three heights.*

Step sideways rather than turning in place, creating parallax (near objects shifting more than distant ones) so Spirula Studio can measure depth.
Overlap every surface across neighbouring shots, keeping your shadow, bystanders and swaying plants out of frame.
Walk around tabletop objects instead of spinning them against a fixed room, because a fixed background confuses camera alignment; if you use a turntable, mask out the background before training.

![Three geometry panels: panel 1 (solid frame, checkmark) shows two sideways cameras whose rays cross at a near object; panel 2 (dashed frame, cross) shows one camera pivoting in place without crossing rays; panel 3 shows two frames (3 and 4) sharing a hatched middle overlap (5).](graphics/05-parallax-and-overlap.svg)
*1: stepping sideways shifts the subject against the background (parallax) so depth can be measured; 2: turning in place from one spot gives no parallax; 3: first shot's view; 4: next shot's view; 5: shared overlap covering the same surface. Step sideways rather than turning in place, and overlap every surface across neighbouring shots.*

## Matte against shiny objects

Matte, textured surfaces (stone, brick, bark, fabric, wood) align easily because their colour stays constant from every angle.
Glossy plastic, polished metal, glass, mirrors and blank walls change appearance as you move, giving alignment fewer points.
Cover nearby matte structure thoroughly around glossy parts to lock cameras; shiny subjects also need fewer splats when training.

![Three surface panels: panel 1 (checkmark) shows a textured matte block scattering rays evenly to two cameras; panel 2 (dashed, cross) shows a glossy block bouncing one harsh beam to one camera; panel 3 (checkmark) shows cameras locking onto matte base points (3) around a shiny bottle (4).](graphics/06-matte-vs-shiny.svg)
*1: matte, textured surfaces look consistent from every angle and align easily; 2: glossy or transparent surfaces shift appearance as you move, giving fewer points; 3: nearby matte structure photographed thoroughly to lock cameras; 4: shiny subject framed inside it. Always capture plenty of surrounding matte structure around glossy parts.*

## How many pictures, and video against photos

Still photographs give sharper edges than video, especially in crisp bursts with a fast shutter.
No fixed number is right: what counts is that every surface appears in several neighbouring shots.
You do not need hundreds of shots to start, and for one object more than about 1,500 pictures adds nothing, because near-duplicates slow alignment and fill video memory without adding views; thin extra burst shots before importing.

Video works when time is short if you move slowly with a fast shutter.
Spirula Studio can automatically pick the sharpest frame from each short window of video.

![Two tracks: top shows five spaced sharp photos (1) beside a dashed box with cross holding six piled duplicate burst shots (2); bottom shows video in three windows of three frames (3), blurry frames crossed out and one sharp frame kept per window (4).](graphics/07-photos-vs-video-frames.svg)
*1: still photographs give sharp edges at spaced viewpoints; 2: near-duplicate burst shots add no new views and should be thinned before importing; 3: video split into short windows with blurry frames skipped; 4: the sharpest frame kept automatically from each window. Prefer sharp spaced photos, or move slowly with a fast shutter when shooting video.*

## Bringing the pictures into Spirula Studio

![Spirula Studio home window showing the seven starting buttons on the left and the Recent list tabs on the right.](pictures/01-first-window.png)
*Spirula Studio's first window, with its seven starting buttons (including Open an example... and Create Dataset from Photos or Video...); the button How to capture a scene for Spirula Studio opens this guide.*

1. Open Spirula Studio and click **Create Dataset from Photos or Video...** (or **File > New Dataset...**).
2. Click **Add photos...** for a photo folder, or **Add video...** for clips.
3. For video, trim shaky ends in the preview with **Start here** (`I`), **End here** (`O`) and **Whole video**, then set the rate beside each clip (default `2` frames per second, shown as `2 fps`; lower values keep fewer frames).
4. For stills, check **Photos into the dataset** (default **Copy, re-encoded as JPEG**); pick **Copy them** or **Leave them where they are** to skip re-encoding.
5. Choose a separate, empty output dataset folder with **Browse...**.
6. Under **Settings**, leave **Quality** on **High (recommended)**, **Camera / lens** on **OpenCV**, **Camera sharing** on **One camera per folder** and **Image matching** on **Automatic** for a single-lens capture.
7. Tick **Skip blurry frames** (default **Blur threshold** `8` pixels, shown as `8 px`) if shots look soft, and optionally raise **Skip similar frames** above `0` to drop near-duplicates.
8. For video, optionally tick **Adapt the rate to the motion** so turns keep more frames than pauses; **Sharpness window** (default `3`; it appears only after you open the **Advanced** section) picks the sharpest frame per group.
9. Click **Create Dataset** and wait for reconstruction to finish.
10. Check **Frames**, **Sharpness** (video only), **Features**, **Match map** and **Model** for a smooth camera path, then click **Open in Trainer**.

![New Dataset screen with a photo folder and a video clip added on the left, the video preview and trim handles on the right, and Frames kept: about 16 underneath.](pictures/02-new-dataset-photos-and-video.png)
*The New Dataset screen with a photo folder and a video added, the preview with its trim handles, the 2 fps rate box, and Frames kept: about 16.*

![Finished dataset on the Model tab showing 24 of 24 placed cameras arranged in a ring around 12,606 sparse points, the view moved back to show the whole ring, with Open in Trainer at the bottom left.](pictures/03-dataset-model-tab.png)
*A finished dataset on the Model tab, the view moved back with the mouse wheel to show the whole ring: the 24 placed cameras form a clean ring around the sparse points, ready for Open in Trainer.*

## Training the scene

Check the camera and starting-point count at the top of the Trainer sidebar (the **Cameras** and **points** summary).
Under **Preset**, **General purpose (3dgs)** suits most scenes; for one centred object, **Centered object (centered-object)** lowers **Max splats** to `200000` and enables background masking when masks exist.

Under **Basic Options**, verify **Output folder** (default: the dataset's `outputs` folder) and, if you like, enter a **Run name** (left empty, the run is named after the dataset and the time).
Leave **Training steps** at `30000`, **Primitive** on `3dgs`, **Bilateral Grid color correction** and **PPISP color correction** ticked (smoothing small exposure and colour shifts), and **Calibration correction** on `basic`.

![Trainer screen before training with the sparse point cloud and camera ring on the right and Basic Options defaults on the left, including Max splats, Color detail (SH) and Floater suppression.](pictures/04-trainer-sidebar-before-training.png)
*The Trainer sidebar with its defaults before training: Max splats, Color detail (SH) and Floater suppression sit under Basic Options beside the sparse preview.*

Three settings balance detail against video memory:

- **Max splats** (default `1000000`): limits total splats.
  For glossy subjects (glass, chrome, varnished paint), enter a smaller limit near your starting point count (for example `100000` to `250000`) so fewer, larger splats keep reflections smooth instead of speckled.
  For detailed matte scenes (foliage, brick, stone), keep `1000000` or more if memory allows.
- **Color detail (SH)** (default `3`, range `0` to `4`): sets the spherical harmonics degree, which governs how colour and shine vary by viewing angle.
  Keep `3` for reflections, lower towards `0` on matte scenes to cut video memory and file size, and avoid `4` because many viewers lack support.
- **Video memory and resolution**: watch **OOM risk: low**, **OOM risk: medium** or **OOM risk: high** (OOM means out of memory) on the memory bar, and hover for **Biggest savings at the peak**.
  When risk is medium or high, drop **Image resolution** from **native** to `1/2`, cap **Maximum image side** (default `0`, no cap), or lower **Max splats** and **Color detail (SH)**.

![Four numbered boxes in two columns: left shows few large smooth ellipses with checkmark (1) above many tiny speckled ellipses with cross (2); right shows three cameras seeing different shapes and colours on one splat (3) above three seeing the same matte circle (4).](graphics/08-splats-and-sh-balance.svg)
*1: fewer, larger splats keep glossy reflections smooth; 2: too many tiny splats leave shiny surfaces speckled; 3: higher Color detail (SH) lets colour and shine change by viewing angle; 4: lower Color detail (SH) keeps flat matte colour and saves video memory. Match Max splats and Color detail (SH) to shiny or matte subjects.*

Click **Start Training**.
When training ends, Spirula Studio saves `<run>.ply` (the finished splat model) and `<run>.tar` automatically in a folder named for the run inside **Output folder**, with no export step.

![Trainer screen after the default training of 30,000 steps showing the trained 3D splat duck in the viewport and, below it, the video memory bar at 0.41 / 1.03 / 12.00 GiB.](pictures/05-trainer-after-training-vram-bar.png)
*The Trainer after the default training of 30,000 steps, showing the trained splat in 3D view and the video memory bar (0.41 / 1.03 / 12.00 GiB) underneath. While training runs, OOM risk stands beside the bar: how likely the training is to run out of video memory.*

## Reading the result and fixing poor geometry

Orbit **3D view** while training runs, using **live** for updates and **cameras** for camera poses (both ticked by default), and press **Reset view** to recentre.
If the view stays empty after training, set **center** to `point cloud median` and press **Reset view** again.
In **Metrics**, the plot defaults to **PSNR** (right-click for **SSIM**, **Loss** or **Loss (log)**), and the summary beneath always prints splat count, PSNR, SSIM and loss.
Higher PSNR and SSIM mean closer matches to your photos, though high camera-view scores can still hide stray wisps ("floaters") seen off-path.

Switch to **Images** to compare **Photograph** against **Render** using **Separate images** or **Blend**, with **Error map** ticked so **Detail error** marks mismatches.

![Two zones: left shows three panes with a clean photo (1), a render with a notched rim and two wisps (2), and a dark error map highlighting those flaws in hatched amber (3); right top-down view shows the camera arc (4) and an off-path view revealing hatched wisps in mid-air (5).](graphics/09-compare-and-floaters.svg)
*1: Photograph; 2: Render showing a soft edge flaw and stray wisps; 3: Detail error highlighting each mismatch; 4: camera path where scores can still look high; 5: stray wisps (floaters) revealed when orbiting off-path. Check Images with Error map enabled, and orbit off the camera path to catch floaters.*

![Images view comparing three panes side by side for one training frame: Photograph on the left, Render in the centre, and Detail error heatmap on the right.](pictures/06-images-comparison.png)
*The Images view comparing Photograph, Render and Detail error side by side for one training picture.*

If surfaces look hollow, bent or noisy:

- Raise **Floater suppression** (default `off`) to `mild` or `moderate`; keep `strong` for stubborn noise, as it can soften thin detail.
- On the dataset screen, tick **Estimate depth and normals** for **Normal maps** (surface direction) and optional **Depth maps** (surface distance), with **Geometry model** on **MoGe-2 base**. The first time, click **Get the geometry model**: the app center opens at that model's entry, where you see the size, then the licence, before anything is downloaded. Install the model there and come back to Spirula Studio. Then click **Update Dataset** and re-train with **Use dataset normal maps** (and optionally **Use dataset depth maps**) ticked.
- Open **Edit Reconstruction** on the dataset screen if stray cameras drifted off-path.

## Seeing it in 3D

Open **View** and make sure **Enable 3D** is ticked to see the scene, or any `.ply` opened via **File > Open a Splat File...**, in stereo 3D.
Spirula Studio sends full side-by-side eyes to the desktop, so it works on 3D TVs and projectors, VR headsets, glasses-free 3D displays, any monitor with red-cyan glasses, and a plain 2D monitor without any change.

![Left-to-right stereo flow: one frame split into a left-eye view (1) and a right-eye view (2) with the pot shifted slightly horizontally in opposite directions, passing through a desktop stereo box (3) into a 3D monitor showing one pot with depth in front of a recessed plane (4).](graphics/10-stereo-two-eyes-to-depth.svg)
*1: left-eye view; 2: right-eye view beside it in one full side-by-side frame; 3: the desktop adapting the pair to your 3D screen's format; 4: one picture with depth on your display. Keep View > Enable 3D ticked, and set screen format, eye order and depth limits in View > Display Settings.*

With **Enable 3D** ticked, **Render width per eye** (default `1024` pixels) appears under **View**; open **View > Display Settings** to choose your 3D screen's format, eye order and depth limits.

![The trained scene in Spirula Studio with View > Enable 3D ticked, shown as the left eye's view only. The picture is a link to the 3D picture, which holds both eyes' views.](pictures/07-result-in-3d.pns)
*The trained scene with View > Enable 3D ticked, shown here as one view, the left eye's. Click the picture to open the 3D picture with both views: a full side-by-side pair (PNG with the sTER chunk), in which the scene has depth and the menus and panels stay flat at the screen plane.*

## Going further

- **360-degree footage:** choose **360 camera (360-camera)** under **Preset** on both screens. Whoever holds the camera is in every 360-degree picture, so always mask that person out: on the dataset screen this preset already ticks **Remove moving or unwanted objects** and fills in people under **What to remove**; the next line says how to get the models it needs. Only for a GoPro `.360` file, also pick **Perspective views** or **Equirectangular panorama** under **Unwrap into (360 video)**.
- **Masking moving objects or turntables:** tick **Remove moving or unwanted objects** (with **Hide masked areas from the reconstruction too** ticked). This needs two models. The first time, click **Get the model**: the app center opens at the entry for the masking model. Install it there, come back and click **Get the model** again: the second entry is for the model that finds things by name. For each of them you see the size, then the licence, before anything is downloaded. Then type what to mask, in English words, under **What to remove**, and check the result with **Try the mask...**. Fix misses in **Correct Masks** (**Pen** and **Propagate**), and pick **Ignore distractors** or **Cut out background** under **Mask mode**.
- **Denser starting points:** tick **Enable dense reconstruction**. The first time, click **Get the dense matching model**: the app center opens at that model's entry, where you see the size, then the licence, before anything is downloaded. Install the model there and come back. Then click **Create Dataset** or **Update Dataset**, and keep **Starting points** on **Dense cloud** in the Trainer.
- **Stopping and resuming:** use **Pause** to inspect, or **Stop** then **Stop and Save** to resume later via **File > Resume Training...**.

## Credits

- Capture and training method adapted in our own words from Andrey Lebrov's video: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Spirula Studio's own steps checked against Olli Huttunen's three-part tutorial: [Part 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Part 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Part 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio is by Harry Chen (`harry7557558`), released under the GNU General Public License v3.0 (GPL-3.0).
