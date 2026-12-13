# digiKam and Showfoto: model files from the system, no question at start (row 748, continuation 1)

digikam 4:9.1.0-1+stereo3d7+lc1 (with showfoto) from the staged +stereo3d6+lc1 of milestone 1 (`../photo-mpo-dimensions-748`).
The model files come from the packages of `../digikam-models`, downloaded from KDE while they are installed.

- `patches/digikam-models-from-the-system.patch`:
  - the start-up download check of `core/app/main/main.cpp` and `core/showfoto/main/main.cpp` is gone;
  - `SystemSettings::getFacesEngineFile()` finds a model file in the account's folder first, then in the system's data folders (`digikam/facesengine`); `DNNModelBase` and the aesthetic detector use it;
  - a feature used without its files calls `FilesDownloader::notifyMissingFiles()`, which says once per process and feature which package brings them;
  - the download dialog's list counts each file once (EfficientNet B7 was listed twice) and its text no longer promises a question at the next start.
- `patches/digikam-models-from-the-system.po.patch`: those strings in pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW, after the translation catalogue; made by `catalogue.py SOURCE_TREE` (it refuses a msgid that already exists).
- `build.sh WORK REPO STAGE [IMAGE]`: the source (`next-source.sh`, where quilt is) and the package build with the link and start gate against the +stereo3d6 packages.

Credits: digiKam's FilesDownloader and SystemSettings are Maik Qualmann's (filesdownloader_helpers.cpp: "2020-2024 by Maik Qualmann"); digiKam's authors.
