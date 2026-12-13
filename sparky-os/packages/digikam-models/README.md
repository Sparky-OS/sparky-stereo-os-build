# digiKam's model files, downloaded while they are installed

Queue row 748.
digiKam 9.1.0 and Showfoto asked every new account at start to download model files from KDE (Showfoto 232,589 bytes, digiKam 976,934,014 bytes in 10 files; its dialog said "11 files, 1.2 GiB" because EfficientNet B7 is listed twice).
The edition's rule is that a download a shipped program needs happens while the program is installed, said with its size, never at first start and never on the image.

| Package | Feature | Files | Bytes |
| --- | --- | --- | --- |
| digikam-models-faces | face detection and recognition, red-eye removal | YuNet, SFace, the test image | 38,981,855 |
| digikam-models-aesthetics | aesthetic detection (Image Quality Sorter) | Inception v3 weights | 88,007,527 |
| digikam-models-aitools | Auto-Rotate (AI Auto-Tools) | orientation angle network | 345,861,567 |
| digikam-models-autotags | AutoTags Assignment | YOLO11 n and x, EfficientNet B7, COCO and ImageNet class names | 504,083,065 |

Each package carries the edition's install-download declaration (`Sparky-Install-Download-Size`, `-Source`, and `-Metered: hold`).
It also carries a model profile for sparky-stereo-apt's `model-profilectl` (`/usr/share/sparky-install-models/profiles/PKG.json`: digiKam's own file names, sizes and SHA-256 from its `dnnmodels.conf`, fetched from `https://cdn.files.kde.org/digikam/`, the address digiKam's own Try Again uses).
It carries the licence texts, and links from `/usr/share/digikam/facesengine`, where digiKam and Showfoto look, to `/var/lib/digikam/models`, where the files are written.

- **When:** the edition's installer installs the four on the person's machine (its model step, beside the core fonts step).
  A machine installed before they were listed gets them with the desktop meta package's Recommends at its next full upgrade (apt installs a newly added Recommends).
  Which packages are the default is `lists/install-downloads.list`, read by the installer, the image build (they are never on the image) and the meta package.
- **Failures:** on a metered connection nothing is downloaded, and apt and Stereo APTus say so before the installation (`Sparky-Install-Download-Metered: hold`).
  No network, a server error and a file that does not match are kept by sparky-stereo-problems with model-profilectl's output; each has a Repair that runs the same download.
  The package stays installed, and digiKam says what is missing where the feature is used.
- **Removal:** each package can be removed; its downloaded files go with it (`model-profilectl purge`), and the feature, when used, says which package brings them.
- **Checks:** `tests/check-features.py features.json [dnnmodels.conf]` (run at every new digiKam version).

## Credits

digiKam's model list, its download dialog and its file checks are digiKam's (the FilesDownloader and the system settings by Maik Qualmann; digiKam's authors).
The models: YuNet by Shiqi Yu (MIT License); SFace by Yaoyao Zhong, ONNX conversion by Chengrui Wang, OpenCV Zoo (Apache License 2.0); Inception v3 weights from torchvision (BSD 3-Clause License, Soumith Chintala and the PyTorch contributors); Deep Image Orientation Angle Detection by Subhadip Maji and Smarajit Bose (MIT License); Ultralytics YOLO11 by Glenn Jocher, Jing Qiu and Ayush Chaurasia (GNU AGPL 3.0); EfficientNet B7 by Mingxing Tan and Quoc V. Le, Google (Apache License 2.0); the ImageNet class names from the ONNX Model Zoo (Apache License 2.0).
The measurements of milestone 1 of row 748 found the start question and its sizes.
