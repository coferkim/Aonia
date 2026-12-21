# NeteaseCloudMusicApiEnhanced

The Dart module implementations and protocol adaptation are derived from
NeteaseCloudMusicApiEnhanced/api-enhanced 4.41.1
(commit `23d9e9d7ee5dfeccfc3b15916ccd9da1f76d3ea4`).

The MIT License (MIT)

Copyright (c) 2013-2022 Binaryify

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.

## Audio fingerprinting

The on-device audio fingerprint runtime (`assets/recognition/afp.js` and `afp.wasm.js`) is distributed with the upstream `public/audio_match_demo` at the revision above. The upstream demo credits [mos9527/ncm-afp](https://github.com/mos9527/ncm-afp). Aonia captures fifteen seconds on request; only the fingerprint is sent to NetEase.

Windows uses the Microsoft Edge WebView2 loader. Its SDK license and notices are included in `data/licenses/WebView2` in the Windows distribution.

## Record sleeve photography

- `assets/art/tidal.jpg`: [Bahama Banks, Tongue of the Ocean, Bahamas](https://images.nasa.gov/details/sts054-152-102), NASA / Johnson Space Center, STS-54.
- `assets/art/dunes.jpg`: [Namib Desert, Namibia](https://images.nasa.gov/details/PIA17632), NASA/GSFC/METI/ERSDAC/JAROS, and U.S./Japan ASTER Science Team (Terra/ASTER).
- `assets/art/clouds.jpg`: [Clouds off the Aleutian Islands](https://images.nasa.gov/details/GSFC_20171208_Archive_e002158), NASA Goddard Space Flight Center (Aqua/MODIS).

The photographs are fixtures for the documentation previews, not fallback images for real accounts or playlists. Their creators do not endorse Aonia. The application does not bundle music recordings.

## Chinese interface fonts

Both fonts are distributed under the SIL Open Font License, version 1.1. The
license files are bundled in the app with the font files.

- [KN Maiyuan Regular 1.20](https://github.com/NightFurySL2001/KNMaiyuan) (荆南麦圆体) is bundled unmodified. Copyright 2020–2022 The Maiyuan Project Authors. [License](assets/fonts/OFL-Maiyuan.txt).
- Aonia Serif SC derives from [Noto Serif SC 2.003](https://github.com/google/fonts/tree/main/ofl/notoserifsc), weight 500. Copyright 2017–2024 Adobe. [License](assets/fonts/OFL-Serif.txt).

The Aonia Serif SC subset includes common simplified Chinese characters from GB 2312, application
text, punctuation and selected Latin, Cyrillic, Greek, kana and traditional Chinese
characters. It uses a local family name and omits vertical layout tables. The
system supplies missing glyphs.
